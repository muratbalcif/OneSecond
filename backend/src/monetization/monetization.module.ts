import { Body, Controller, Get, Headers, Injectable, Module, Optional, Param, Post, Req, UseGuards } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { Request } from 'express';
import { IsIn, IsInt, IsOptional, IsString, Length, Matches, MaxLength, Min } from 'class-validator';
import { AuthGuard, type AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import {
  AD_REWARD_RULES, AdMobKeyCache, CURRENCY_REWARDS_PER_DAY, SSV_MAX_AGE_MS, parseRewardCustomData, parseSsvQuery,
  utcDayStart, verifySsvSignature,
} from './admob-ssv';
import { LiveConfigService } from '../admin/live-config.service';
import { MzgGrantDto, MzgRevokeDto, PurchaseGrantService } from './purchase-grant.service';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export class PurchaseVerificationDto {
  @IsIn(['android', 'ios']) platform!: 'android' | 'ios';
  @IsString() @Matches(/^[A-Za-z0-9_.-]{3,128}$/) product_id!: string;
  @IsString() @IsOptional() @MaxLength(4096) purchase_token?: string;
  @IsString() @IsOptional() @MaxLength(16384) signed_transaction?: string;
  @IsString() @Length(1, 256) transaction_id!: string;
}

export class RewardStartDto {
  @IsString() @Matches(/^[A-Za-z0-9_-]{8,128}$/) request_id!: string;
  @IsString() @Matches(/^[a-z][a-z0-9_]{2,63}$/) placement_id!: string;
  @IsString() @IsIn(['daily_bonus', 'double_coins', 'shop_bonus', 'cosmetic_trial']) reward_type!: string;
  @IsInt() @Min(0) reward_amount!: number;
}

@Injectable()
export class MonetizationService {
  readonly adMobKeys = new AdMobKeyCache();

  constructor(private readonly db: PrismaService, private readonly config: Config, @Optional() private readonly live?: LiveConfigService) {}

  async products(platform?: string) {
    this.config.require('FEATURE_MONETIZATION_PRODUCTS');
    const products = await this.db.storeProduct.findMany({ where: { enabled: true, ...(platform ? { platform } : {}) },
      orderBy: [{ platform: 'asc' }, { id: 'asc' }] });
    return { products: products.map(({ id, platform: store, productType, catalogVersion }) => ({
      product_id: id, platform: store, product_type: productType, catalog_version: catalogVersion,
    })) };
  }

  async entitlements(playerId: string) {
    this.config.require('FEATURE_PURCHASE_VERIFICATION');
    return { entitlements: await this.db.monetizationEntitlement.findMany({
      where: { playerId, revokedAt: null }, select: { entitlementId: true, productId: true, transactionId: true, grantedAt: true },
      orderBy: { grantedAt: 'desc' },
    }) };
  }

  verifyPurchase(_playerId: string, _input: PurchaseVerificationDto): never {
    this.config.require('FEATURE_PURCHASE_VERIFICATION');
    if (_input.platform === 'android' && !_input.purchase_token) {
      throw new ApiError(400, 'STORE_EVIDENCE_REQUIRED', 'The Android purchase token is required.');
    }
    if (_input.platform === 'ios' && !_input.signed_transaction) {
      throw new ApiError(400, 'STORE_EVIDENCE_REQUIRED', 'The signed iOS transaction is required.');
    }
    // Client verification now goes to MZG Studio; this legacy route stays fail-closed.
    throw new ApiError(503, 'STORE_VERIFIER_MOVED', 'Verify purchases through the MZG Studio purchase API.');
  }

  startReward(_playerId: string, _input: object): never {
    this.config.require('FEATURE_REWARDED_ADS');
    throw new ApiError(503, 'REWARD_VERIFIER_UNAVAILABLE', 'Reward verification is not configured.');
  }

  /**
   * AdMob rewarded SSV callback: verifies Google's signature, then grants the server-side payout exactly once.
   * Replay protection: transaction_id and request_id are both unique on RewardedAdGrant. Limits are enforced here,
   * so a modified client cannot raise payouts or daily counts. Always 200 for a verified callback (even when the
   * grant is refused by a limit) so AdMob does not retry it.
   */
  async acceptAdMobSsv(rawQuery: string, now = new Date()) {
    try {
      return await this.verifyAdMobSsv(rawQuery, now);
    } catch (error) {
      // OS-43E.1 failure metrics: only the error code and ad unit, never the user, signature or custom data.
      if (error instanceof ApiError && error.code !== 'FEATURE_DISABLED') {
        const adUnit = /(?:^|&)ad_unit=([^&]{1,64})/.exec(rawQuery)?.[1] ?? null;
        try {
          await this.db.adSsvRejection.create({ data: { code: error.code.slice(0, 48), adUnit } });
          await this.db.adSsvRejection.deleteMany({ where: { createdAt: { lt: new Date(now.getTime() - 90 * 86_400_000) } } });
        } catch {
          // Metrics only: a failed write must never change the callback's answer.
        }
      }
      throw error;
    }
  }

  private async verifyAdMobSsv(rawQuery: string, now: Date) {
    this.config.require('FEATURE_ADMOB_SSV');
    const callback = parseSsvQuery(rawQuery);
    const pem = await this.adMobKeys.key(callback.keyId);
    if (!pem) throw new ApiError(400, 'SSV_UNKNOWN_KEY', 'The SSV signing key is not known.');
    if (!verifySsvSignature(callback.message, callback.signature, pem)) {
      throw new ApiError(403, 'SSV_INVALID_SIGNATURE', 'The SSV signature is invalid.');
    }
    // Google's own verification ping has no user/custom data: acknowledge it without granting.
    if (!callback.userId && !callback.customData) return { ok: true, status: 'VERIFIED_PING' };
    if (Math.abs(now.getTime() - callback.timestampMs) > SSV_MAX_AGE_MS) {
      throw new ApiError(400, 'SSV_EXPIRED', 'The SSV callback is too old.');
    }
    const units = this.config.adMobRewardedAdUnits;
    if (units.length > 0 && !units.includes(callback.adUnit)) {
      throw new ApiError(400, 'SSV_UNKNOWN_AD_UNIT', 'The rewarded ad unit is not registered.');
    }
    if (!UUID.test(callback.userId)) throw new ApiError(400, 'SSV_INVALID_USER', 'The SSV user id is invalid.');
    const { rewardType, requestId } = parseRewardCustomData(callback.customData);
    return this.grantAdReward(callback.userId, requestId, rewardType, callback.transactionId, callback.adUnit, now);
  }

  async grantAdReward(playerId: string, requestId: string, rewardType: string, providerTransactionId: string,
      placementId: string, now = new Date()) {
    const rule = AD_REWARD_RULES[rewardType];
    if (!rule) throw new ApiError(400, 'SSV_INVALID_CUSTOM_DATA', 'The reward type is not recognised.');
    const player = await this.db.player.findFirst({ where: { id: playerId, deletingAt: null }, select: { id: true } });
    if (!player) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The rewarded player was not found.');
    const ledgerId = `ad:${requestId}`;
    try {
      return await this.db.$transaction(async (tx) => {
        await tx.currencyWallet.upsert({ where: { playerId }, create: { playerId, balance: 0 }, update: {} });
        await tx.$queryRaw`SELECT "playerId" FROM "CurrencyWallet" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;
        const replay = await tx.rewardedAdGrant.findFirst({
          where: { OR: [{ providerTransactionId }, { requestId }] },
        });
        if (replay) {
          if (replay.playerId !== playerId || replay.requestId !== requestId) {
            throw new ApiError(409, 'SSV_REPLAY_CONFLICT', 'The ad transaction is already bound to another reward.');
          }
          return { ok: true, duplicate: true, status: replay.status, request_id: requestId };
        }
        const dayStart = utcDayStart(now);
        const today = await tx.rewardedAdGrant.groupBy({
          by: ['rewardType'],
          where: { playerId, status: 'GRANTED', createdAt: { gte: dayStart }, rewardType: { in: Object.keys(AD_REWARD_RULES) } },
          _count: { _all: true },
        });
        const sameType = today.find((row) => row.rewardType === rewardType)?._count._all ?? 0;
        const combined = today.reduce((sum, row) => sum + row._count._all, 0);
        // OS-43A: a published ads policy may lower (never raise) the per-type daily limit.
        const limits = this.live?.current('ads').payload.rewarded_daily_limits as Record<string, number> | undefined;
        const perDay = Math.min(rule.perDay, typeof limits?.[rewardType] === 'number' ? limits[rewardType] : rule.perDay);
        const refused = sameType >= perDay || combined >= CURRENCY_REWARDS_PER_DAY;
        // OS-43E.1: a published ads policy may lower (never raise) the payout; validation enforces 1..rule.amount.
        const amounts = this.live?.current('ads').payload.rewarded_amounts as Record<string, number> | undefined;
        const configured = amounts?.[rewardType];
        const amount = typeof configured === 'number' && Number.isInteger(configured) && configured > 0 ? Math.min(rule.amount, configured) : rule.amount;
        await tx.rewardedAdGrant.create({
          data: {
            playerId, requestId, placementId: placementId.slice(0, 64), rewardType, rewardAmount: refused ? 0 : amount,
            providerTransactionId, status: refused ? 'LIMIT_REACHED' : 'GRANTED', grantedAt: refused ? null : now,
          },
        });
        if (!refused) {
          await tx.currencyTransaction.create({
            data: {
              playerId, id: ledgerId, transactionType: 'EARN', amount,
              sourceType: `rewarded_ad_${rewardType}`, sourceId: requestId, synchronizationStatus: 'SERVER_CONFIRMED',
            },
          });
          await tx.currencyWallet.update({
            where: { playerId }, data: { balance: { increment: amount }, revision: { increment: 1 } },
          });
        }
        return { ok: true, duplicate: false, status: refused ? 'LIMIT_REACHED' : 'GRANTED', request_id: requestId };
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error: unknown) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        const existing = await this.db.rewardedAdGrant.findUnique({ where: { requestId } });
        if (existing?.playerId === playerId) return { ok: true, duplicate: true, status: existing.status, request_id: requestId };
      }
      throw error;
    }
  }

  /** Client polling / recovery: PENDING until Google's SSV callback has arrived. */
  async rewardStatus(playerId: string, requestId: string) {
    this.config.require('FEATURE_REWARDED_ADS');
    if (!/^[A-Za-z0-9_:-]{8,128}$/.test(requestId)) throw new ApiError(400, 'INVALID_REQUEST_ID', 'The reward request id is invalid.');
    const grant = await this.db.rewardedAdGrant.findFirst({ where: { requestId, playerId } });
    const wallet = await this.db.currencyWallet.findUnique({ where: { playerId } });
    return {
      request_id: requestId,
      status: grant?.status ?? 'PENDING',
      reward_type: grant?.rewardType ?? null,
      reward_amount: grant?.rewardAmount ?? 0,
      wallet_balance: wallet?.balance ?? null,
      wallet_revision: wallet?.revision ?? null,
    };
  }
}

@Controller('monetization')
@UseGuards(AuthGuard)
class MonetizationController {
  constructor(private readonly monetization: MonetizationService) {}

  @Get('products') products() { return this.monetization.products(); }
  @Get('entitlements') entitlements(@CurrentPlayer() player: AuthenticatedPlayer) { return this.monetization.entitlements(player.id); }
  @Post('purchases/verify') verify(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PurchaseVerificationDto) {
    return this.monetization.verifyPurchase(player.id, body);
  }
  @Get('rewards/:requestId') rewardStatus(@CurrentPlayer() player: AuthenticatedPlayer, @Param('requestId') requestId: string) {
    return this.monetization.rewardStatus(player.id, requestId);
  }
  @Post('rewards/start') startReward(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: RewardStartDto) {
    return this.monetization.startReward(player.id, body);
  }
}

@Controller('monetization/admob')
class AdMobSsvController {
  constructor(private readonly monetization: MonetizationService) {}
  // The raw query string is needed: Google signs the exact bytes before `&signature=`.
  @Get('ssv') callback(@Req() request: Request) {
    const url = request.originalUrl ?? request.url ?? '';
    return this.monetization.acceptAdMobSsv(url.includes('?') ? url.slice(url.indexOf('?') + 1) : '');
  }
  @Post('google/notifications') googleNotifications() {
    throw new ApiError(503, 'STORE_NOTIFICATION_VERIFIER_UNAVAILABLE', 'Google store notifications are not configured.');
  }
  @Post('apple/notifications') appleNotifications() {
    throw new ApiError(503, 'STORE_NOTIFICATION_VERIFIER_UNAVAILABLE', 'Apple store notifications are not configured.');
  }
}

/** MZG Studio server-to-server grants (HMAC). Not under /api/v1. */
@Controller('internal/v1/purchases')
class InternalPurchaseController {
  constructor(private readonly grants: PurchaseGrantService) {}

  @Post('grant')
  grant(
    @Headers('x-mzg-grant-signature') signature: string | undefined,
    @Headers('idempotency-key') _idempotency: string | undefined,
    @Body() body: MzgGrantDto,
  ) {
    return this.grants.grant(signature, body);
  }

  @Post('revoke')
  revoke(
    @Headers('x-mzg-grant-signature') signature: string | undefined,
    @Headers('idempotency-key') _idempotency: string | undefined,
    @Body() body: MzgRevokeDto,
  ) {
    return this.grants.revoke(signature, body);
  }
}

@Module({
  controllers: [MonetizationController, AdMobSsvController, InternalPurchaseController],
  providers: [MonetizationService, PurchaseGrantService],
})
export class MonetizationModule {}

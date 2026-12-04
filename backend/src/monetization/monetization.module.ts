import { Body, Controller, Get, Headers, Injectable, Module, Post, Query, UseGuards } from '@nestjs/common';
import { IsIn, IsInt, IsOptional, IsString, Length, Matches, MaxLength, Min } from 'class-validator';
import { AuthGuard, type AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { MzgGrantDto, MzgRevokeDto, PurchaseGrantService } from './purchase-grant.service';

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
  constructor(private readonly db: PrismaService, private readonly config: Config) {}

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

  acceptAdMobSsv(_query: Record<string, string>): never {
    this.config.require('FEATURE_ADMOB_SSV');
    throw new ApiError(503, 'SSV_VERIFIER_UNAVAILABLE', 'AdMob server-side verification is not configured.');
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
  @Post('rewards/start') startReward(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: RewardStartDto) {
    return this.monetization.startReward(player.id, body);
  }
}

@Controller('monetization/admob')
class AdMobSsvController {
  constructor(private readonly monetization: MonetizationService) {}
  @Get('ssv') callback(@Query() query: Record<string, string>) { return this.monetization.acceptAdMobSsv(query); }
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

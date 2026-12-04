import { createHmac, timingSafeEqual } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import { IsArray, IsIn, IsInt, IsString, Length, Matches, Max, Min } from 'class-validator';
import { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { PURCHASE_PRODUCTS } from './product-registry';

export class MzgGrantDto {
  @IsString() @Length(8, 64) transactionId!: string;
  @IsString() @Length(1, 128) applicationId!: string;
  @IsString() @Length(1, 128) playerId!: string;
  @IsString() @Matches(/^[A-Za-z0-9_.-]{3,128}$/) productId!: string;
  @IsIn(['NON_CONSUMABLE', 'CONSUMABLE', 'SUBSCRIPTION']) productType!: string;
  @IsArray() @IsString({ each: true }) entitlementIds!: string[];
  @IsInt() @Min(0) @Max(1_000_000) coinAmount!: number;
  @IsInt() @Min(1) @Max(99) quantity!: number;
  @IsIn(['android', 'ios']) platform!: 'android' | 'ios';
  @IsString() @Length(1, 256) externalTransactionId!: string;
  @IsString() @Length(8, 128) idempotencyKey!: string;
}

export class MzgRevokeDto {
  @IsString() @Length(8, 64) transactionId!: string;
  @IsString() @Length(1, 128) applicationId!: string;
  @IsString() @Length(1, 128) playerId!: string;
  @IsString() @Matches(/^[A-Za-z0-9_.-]{3,128}$/) productId!: string;
  @IsIn(['android', 'ios']) platform!: 'android' | 'ios';
  @IsString() @Length(8, 128) idempotencyKey!: string;
  @IsString() @Length(1, 64) reason!: string;
}

/** Must match MZG Studio grant-dispatcher JSON key order for HMAC. */
export function canonicalGrantPayload(input: MzgGrantDto): string {
  return JSON.stringify({
    transactionId: input.transactionId,
    applicationId: input.applicationId,
    playerId: input.playerId,
    productId: input.productId,
    productType: input.productType,
    entitlementIds: input.entitlementIds,
    coinAmount: input.coinAmount,
    quantity: input.quantity,
    platform: input.platform,
    externalTransactionId: input.externalTransactionId,
    idempotencyKey: input.idempotencyKey,
  });
}

@Injectable()
export class PurchaseGrantService {
  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  async grant(signature: string | undefined, input: MzgGrantDto) {
    this.config.require('FEATURE_PURCHASE_VERIFICATION');
    this.verifySignature(canonicalGrantPayload(input), signature);
    if (input.applicationId !== 'app_onesecond' && input.applicationId !== 'onesecond') {
      throw new ApiError(400, 'UNKNOWN_APPLICATION', 'Application is not registered for grants.');
    }
    const spec = PURCHASE_PRODUCTS[input.productId];
    if (!spec) throw new ApiError(400, 'INVALID_PRODUCT', 'Product is not registered.');
    if (spec.productType !== input.productType) {
      throw new ApiError(400, 'PRODUCT_TYPE_MISMATCH', 'Product type does not match the registry.');
    }
    const expectedCoins = spec.coinAmount * input.quantity;
    if (input.coinAmount !== expectedCoins) {
      throw new ApiError(400, 'COIN_AMOUNT_MISMATCH', 'Coin amount must match the server registry.');
    }
    if (JSON.stringify([...input.entitlementIds].sort()) !== JSON.stringify([...spec.entitlementIds].sort())) {
      throw new ApiError(400, 'ENTITLEMENT_MISMATCH', 'Entitlements must match the server registry.');
    }

    const identity = await this.db.playerIdentity.findUnique({ where: { firebaseUid: input.playerId } });
    if (!identity) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'Player identity was not found.');
    const playerId = identity.playerId;
    const ledgerId = `iap:${input.transactionId}`;

    try {
      return await this.db.$transaction(async (tx) => {
        await tx.currencyWallet.upsert({ where: { playerId }, create: { playerId, balance: 0 }, update: {} });
        await tx.$queryRaw`SELECT "playerId" FROM "CurrencyWallet" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;

        const existing = await tx.monetizationPurchase.findUnique({
          where: { platform_transactionId: { platform: input.platform, transactionId: input.transactionId } },
        });
        if (existing) {
          if (existing.playerId !== playerId || existing.productId !== input.productId) {
            throw new ApiError(409, 'GRANT_CONFLICT', 'Transaction is already bound to another grant.');
          }
          const wallet = await tx.currencyWallet.findUniqueOrThrow({ where: { playerId } });
          return {
            ok: true,
            duplicate: true,
            transactionId: input.transactionId,
            walletBalance: wallet.balance,
            walletRevision: wallet.revision,
          };
        }

        await tx.storeProduct.upsert({
          where: { id: input.productId },
          create: {
            id: input.productId,
            platform: input.platform,
            productType: spec.productType,
            enabled: true,
            catalogVersion: 1,
          },
          update: { enabled: true, productType: spec.productType, platform: input.platform },
        });

        await tx.monetizationPurchase.create({
          data: {
            playerId,
            productId: input.productId,
            platform: input.platform,
            transactionId: input.transactionId,
            originalTransactionId: input.externalTransactionId,
            status: 'GRANTED',
            environment: 'PRODUCTION',
            verifiedAt: new Date(),
          },
        });

        if (expectedCoins > 0) {
          const prior = await tx.currencyTransaction.findUnique({
            where: { playerId_id: { playerId, id: ledgerId } },
          });
          if (!prior) {
            await tx.currencyTransaction.create({
              data: {
                playerId,
                id: ledgerId,
                transactionType: 'EARN',
                amount: expectedCoins,
                sourceType: 'iap_grant',
                sourceId: input.productId,
                synchronizationStatus: 'SERVER_CONFIRMED',
              },
            });
            await tx.currencyWallet.update({
              where: { playerId },
              data: { balance: { increment: expectedCoins }, revision: { increment: 1 } },
            });
          }
        }

        for (const entitlementId of spec.entitlementIds) {
          await tx.monetizationEntitlement.upsert({
            where: {
              playerId_entitlementId_transactionId: {
                playerId,
                entitlementId,
                transactionId: input.transactionId,
              },
            },
            create: {
              playerId,
              entitlementId,
              productId: input.productId,
              transactionId: input.transactionId,
            },
            update: { revokedAt: null },
          });
        }

        const wallet = await tx.currencyWallet.findUniqueOrThrow({ where: { playerId } });
        return {
          ok: true,
          duplicate: false,
          transactionId: input.transactionId,
          walletBalance: wallet.balance,
          walletRevision: wallet.revision,
        };
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error: unknown) {
      if (error instanceof ApiError) throw error;
      const known = error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002';
      if (known) {
        const existing = await this.db.monetizationPurchase.findUnique({
          where: { platform_transactionId: { platform: input.platform, transactionId: input.transactionId } },
        });
        if (existing?.playerId === playerId) {
          const wallet = await this.db.currencyWallet.findUniqueOrThrow({ where: { playerId } });
          return {
            ok: true,
            duplicate: true,
            transactionId: input.transactionId,
            walletBalance: wallet.balance,
            walletRevision: wallet.revision,
          };
        }
      }
      throw error;
    }
  }

  /**
   * Refund/revoke from MZG Studio. Non-consumable entitlements are revoked when no other
   * active grant still provides them. Consumable SC is never clawed back from the wallet
   * (spent SC must not drive the balance negative); a ledger REVOKE marker is recorded.
   */
  async revoke(signature: string | undefined, input: MzgRevokeDto) {
    this.config.require('FEATURE_PURCHASE_VERIFICATION');
    const canonical = JSON.stringify({
      transactionId: input.transactionId,
      applicationId: input.applicationId,
      playerId: input.playerId,
      productId: input.productId,
      platform: input.platform,
      idempotencyKey: input.idempotencyKey,
      reason: input.reason,
    });
    this.verifySignature(canonical, signature);
    if (input.applicationId !== 'app_onesecond' && input.applicationId !== 'onesecond') {
      throw new ApiError(400, 'UNKNOWN_APPLICATION', 'Application is not registered for grants.');
    }
    const spec = PURCHASE_PRODUCTS[input.productId];
    if (!spec) throw new ApiError(400, 'INVALID_PRODUCT', 'Product is not registered.');
    const identity = await this.db.playerIdentity.findUnique({ where: { firebaseUid: input.playerId } });
    if (!identity) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'Player identity was not found.');
    const playerId = identity.playerId;

    return this.db.$transaction(async (tx) => {
      const purchase = await tx.monetizationPurchase.findUnique({
        where: { platform_transactionId: { platform: input.platform, transactionId: input.transactionId } },
      });
      if (!purchase) {
        return { ok: true, duplicate: false, status: 'UNKNOWN_TRANSACTION' };
      }
      if (purchase.playerId !== playerId) {
        throw new ApiError(409, 'GRANT_CONFLICT', 'Transaction is bound to another player.');
      }
      if (purchase.status === 'REVOKED') {
        return { ok: true, duplicate: true, status: 'REVOKED' };
      }

      await tx.monetizationPurchase.update({
        where: { id: purchase.id },
        data: { status: 'REVOKED', revokedAt: new Date() },
      });

      for (const entitlementId of spec.entitlementIds) {
        await tx.monetizationEntitlement.updateMany({
          where: { playerId, entitlementId, transactionId: input.transactionId, revokedAt: null },
          data: { revokedAt: new Date() },
        });
      }

      // Consumable SC policy: never claw back wallet balance (may already be spent).
      // Audit only — CurrencyTransaction.amount CHECK requires amount > 0.
      await tx.auditLog.create({
        data: {
          playerId,
          action: `IAP_REVOKED:${input.productId}:${input.reason}`.slice(0, 64),
        },
      });

      return { ok: true, duplicate: false, status: 'REVOKED' };
    });
  }

  private verifySignature(rawBody: string, signature: string | undefined) {
    const secret = this.config.purchaseGrantSecret;
    if (!secret) throw new ApiError(503, 'GRANT_SECRET_MISSING', 'Purchase grant secret is not configured.');
    if (!signature || !/^[a-f0-9]{64}$/i.test(signature)) {
      throw new ApiError(401, 'GRANT_SIGNATURE_INVALID', 'Grant signature is missing or invalid.');
    }
    const expected = createHmac('sha256', secret).update(rawBody).digest('hex');
    const left = Buffer.from(expected, 'utf8');
    const right = Buffer.from(signature.toLowerCase(), 'utf8');
    if (left.length !== right.length || !timingSafeEqual(left, right)) {
      throw new ApiError(401, 'GRANT_SIGNATURE_INVALID', 'Grant signature mismatch.');
    }
  }
}

import { Body, Controller, Get, Headers, Injectable, Module, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { IsInt, IsObject, IsOptional, IsString, Length, Matches, Min } from 'class-validator';
import { Prisma } from '@prisma/client';
import { AuthGuard, type AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';

export class PurchaseDto {
  @IsString() @Matches(/^[A-Za-z0-9_-]{3,64}$/) offer_id!: string;
  @IsInt() @Min(1) expected_catalog_version!: number;
  @IsString() @Length(8, 96) @Matches(/^[A-Za-z0-9_-]+$/) idempotency_key!: string;
}

export class LoadoutDto {
  @IsObject() payload!: Record<string, unknown>;
  @IsOptional() @IsInt() @Min(0) expected_revision?: number;
}

@Injectable()
export class EconomyService {
  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  async catalog(id?: string) {
    this.config.require('FEATURE_COSMETICS');
    if (id) {
      const item = await this.db.cosmeticCatalogItem.findUnique({ where: { id } });
      if (!item || !item.enabled) throw new ApiError(404, 'ITEM_UNAVAILABLE', 'The cosmetic is unavailable.');
      return { catalog_version: item.catalogVersion, item };
    }
    const items = await this.db.cosmeticCatalogItem.findMany({ where: { enabled: true }, orderBy: [{ category: 'asc' }, { sortOrder: 'asc' }] });
    return { catalog_version: Math.max(1, ...items.map((item) => item.catalogVersion)), items };
  }

  async inventory(playerId: string) {
    this.config.require('FEATURE_COSMETICS');
    return { entitlements: await this.db.cosmeticEntitlement.findMany({ where: { playerId }, orderBy: { acquiredAt: 'desc' } }) };
  }

  async loadout(playerId: string) {
    this.config.require('FEATURE_COSMETICS');
    const value = await this.db.cosmeticLoadout.findUnique({ where: { playerId } });
    return value ?? { playerId, revision: 0, payload: this.defaultLoadout() };
  }

  async updateLoadout(playerId: string, input: LoadoutDto) {
    this.config.require('FEATURE_COSMETICS');
    const payload = this.validateLoadout(input.payload);
    return this.db.$transaction(async (tx) => {
      const current = await tx.cosmeticLoadout.findUnique({ where: { playerId } });
      if (current && input.expected_revision !== undefined && current.revision !== input.expected_revision) {
        throw new ApiError(409, 'LOADOUT_CONFLICT', 'The loadout changed on another device.');
      }
      const ownedIds = (await tx.cosmeticEntitlement.findMany({ where: { playerId }, select: { cosmeticId: true } })).map((item) => item.cosmeticId);
      for (const id of this.loadoutIds(payload)) {
        const item = await tx.cosmeticCatalogItem.findUnique({ where: { id }, select: { unlockPolicy: true } });
        if (!item || (item.unlockPolicy !== 'DEFAULT' && !ownedIds.includes(id))) {
          throw new ApiError(403, 'COSMETIC_NOT_OWNED', 'The cosmetic is not owned by this player.');
        }
      }
      return tx.cosmeticLoadout.upsert({ where: { playerId },
        create: { playerId, payload: payload as Prisma.InputJsonValue, revision: 1 },
        update: { payload: payload as Prisma.InputJsonValue, revision: { increment: 1 } } });
    });
  }

  async wallet(playerId: string) {
    this.config.require('FEATURE_SOFT_CURRENCY');
    const value = await this.ensureWallet(playerId);
    return { currency_code: 'SC', balance: value.balance, revision: value.revision };
  }

  async transactions(playerId: string, limit = 50) {
    this.config.require('FEATURE_SOFT_CURRENCY');
    const safeLimit = Number.isInteger(limit) ? Math.min(100, Math.max(1, limit)) : 50;
    return { transactions: await this.db.currencyTransaction.findMany({ where: { playerId }, orderBy: { createdAt: 'desc' }, take: safeLimit }) };
  }

  async offers() {
    this.config.require('FEATURE_COSMETIC_SHOP');
    return { offers: await this.db.cosmeticCatalogItem.findMany({ where: { enabled: true, unlockPolicy: 'COIN_PURCHASE' },
      orderBy: [{ category: 'asc' }, { sortOrder: 'asc' }] }) };
  }

  async bundles(id?: string) {
    this.config.require('FEATURE_COSMETIC_BUNDLES');
    if (id) {
      const bundle = await this.db.shopBundle.findUnique({ where: { id }, include: { items: { include: { cosmetic: true } } } });
      if (!bundle || !bundle.enabled) throw new ApiError(404, 'ITEM_UNAVAILABLE', 'The bundle is unavailable.');
      return bundle;
    }
    return { bundles: await this.db.shopBundle.findMany({ where: { enabled: true }, include: { items: { include: { cosmetic: true } } } }) };
  }

  async purchase(playerId: string, input: PurchaseDto, retryCount = 0): Promise<Record<string, unknown>> {
    this.config.require('FEATURE_COSMETIC_SHOP');
    this.config.require('FEATURE_SOFT_CURRENCY');
    this.config.require('FEATURE_ONLINE_ECONOMY');
    const previous = await this.db.shopPurchase.findUnique({ where: { playerId_idempotencyKey: { playerId, idempotencyKey: input.idempotency_key } },
      include: { items: true } });
    if (previous) {
      if (previous.offerId !== input.offer_id) throw new ApiError(409, 'IDEMPOTENCY_CONFLICT', 'The key was already used for another offer.');
      return this.purchaseResult(previous, playerId, true);
    }
    await this.ensureWallet(playerId);
    try {
      return await this.db.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT "playerId" FROM "CurrencyWallet" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;
        const existing = await tx.shopPurchase.findUnique({ where: { playerId_idempotencyKey: { playerId, idempotencyKey: input.idempotency_key } }, include: { items: true } });
        if (existing) {
          if (existing.offerId !== input.offer_id) throw new ApiError(409, 'IDEMPOTENCY_CONFLICT', 'The key was already used for another offer.');
          return this.purchaseResult(existing, playerId, true, tx);
        }
        const wallet = await tx.currencyWallet.findUniqueOrThrow({ where: { playerId } });
        const found = await this.resolveOffer(tx, input.offer_id, input.expected_catalog_version, playerId);
        if (found.price <= 0 || found.items.length === 0) throw new ApiError(409, 'ITEM_UNAVAILABLE', 'The offer is unavailable.');
        if (wallet.balance < found.price) throw new ApiError(409, 'INSUFFICIENT_FUNDS', 'The wallet balance is too low.');
        const purchase = await tx.shopPurchase.create({ data: { playerId, idempotencyKey: input.idempotency_key,
          offerId: input.offer_id, offerType: found.type, priceSc: found.price, catalogVersion: input.expected_catalog_version,
          items: { create: found.items.map((item) => ({ cosmeticId: item.id })) } }, include: { items: true } });
        await tx.currencyTransaction.create({ data: { playerId, id: `purchase:${purchase.id}`, transactionType: 'SPEND',
          amount: found.price, sourceType: found.type, sourceId: input.offer_id, synchronizationStatus: 'SERVER_CONFIRMED' } });
        await tx.currencyWallet.update({ where: { playerId }, data: { balance: { decrement: found.price }, revision: { increment: 1 } } });
        await tx.cosmeticEntitlement.createMany({ data: found.items.map((item) => ({ playerId, cosmeticId: item.id,
          acquisitionSource: found.type, sourceTransactionId: `purchase:${purchase.id}`, ownershipScope: 'SERVER_CONFIRMED',
          catalogVersion: input.expected_catalog_version })), skipDuplicates: true });
        const updatedWallet = await tx.currencyWallet.findUniqueOrThrow({ where: { playerId } });
        return { status: 'SUCCESS', duplicate: false, purchase, price_sc: found.price, wallet_balance: updatedWallet.balance };
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error: unknown) {
      const known = error instanceof Prisma.PrismaClientKnownRequestError;
      const serialized = known && (error.code === 'P2034' || (error.code === 'P2010' && error.meta?.code === '40001'));
      if (known && (error.code === 'P2002' || serialized)) {
        const committed = await this.db.shopPurchase.findUnique({ where: { playerId_idempotencyKey: { playerId, idempotencyKey: input.idempotency_key } }, include: { items: true } });
        if (committed?.offerId === input.offer_id) return this.purchaseResult(committed, playerId, true);
        if (serialized && retryCount < 3) return this.purchase(playerId, input, retryCount + 1);
      }
      throw error;
    }
  }

  async purchaseById(playerId: string, id: string) {
    const purchase = await this.db.shopPurchase.findFirst({ where: { id, playerId }, include: { items: true } });
    if (!purchase) throw new ApiError(404, 'NOT_FOUND', 'The purchase was not found.');
    return this.purchaseResult(purchase, playerId, false);
  }

  private async resolveOffer(tx: Prisma.TransactionClient, offerId: string, version: number, playerId: string) {
    const owned = new Set((await tx.cosmeticEntitlement.findMany({ where: { playerId }, select: { cosmeticId: true } })).map((entry) => entry.cosmeticId));
    const single = await tx.cosmeticCatalogItem.findUnique({ where: { id: offerId } });
    if (single) {
      if (!single.enabled || single.catalogVersion !== version || single.availabilityPolicy !== 'ALWAYS'
          || single.unlockPolicy !== 'COIN_PURCHASE' || owned.has(single.id)) {
        throw new ApiError(409, owned.has(single.id) ? 'ALREADY_OWNED' : 'ITEM_UNAVAILABLE', 'The offer is unavailable.');
      }
      return { type: 'COSMETIC', price: single.priceSc, items: [single] };
    }
    const bundle = await tx.shopBundle.findUnique({ where: { id: offerId }, include: { items: { include: { cosmetic: true } } } });
    this.config.require('FEATURE_COSMETIC_BUNDLES');
    if (!bundle || !bundle.enabled || bundle.catalogVersion !== version) throw new ApiError(409, 'ITEM_UNAVAILABLE', 'The bundle is unavailable.');
    const items = bundle.items.map((entry) => entry.cosmetic).filter((item) => !owned.has(item.id));
    if (items.length === 0) throw new ApiError(409, 'ALREADY_OWNED', 'The bundle contents are already owned.');
    if (items.some((item) => !item.enabled || item.availabilityPolicy !== 'ALWAYS' || !['COIN_PURCHASE', 'BUNDLE'].includes(item.unlockPolicy))) {
      throw new ApiError(409, 'ITEM_UNAVAILABLE', 'The bundle contains an unavailable item.');
    }
    return { type: 'BUNDLE', price: Math.min(bundle.priceSc, items.reduce((total, item) => total + item.priceSc, 0)), items };
  }

  private async ensureWallet(playerId: string) {
    try {
      return await this.db.$transaction(async (tx) => {
        await tx.currencyWallet.upsert({ where: { playerId }, create: { playerId, balance: 0 }, update: {} });
        const starter = await tx.currencyTransaction.findUnique({ where: { playerId_id: { playerId, id: 'starter:online-profile' } } });
        if (!starter) {
          await tx.currencyTransaction.create({ data: { playerId, id: 'starter:online-profile', transactionType: 'EARN', amount: 200,
            sourceType: 'initial_profile', sourceId: playerId, synchronizationStatus: 'SERVER_CONFIRMED' } });
          await tx.currencyWallet.update({ where: { playerId }, data: { balance: { increment: 200 }, revision: { increment: 1 } } });
        }
        return tx.currencyWallet.findUniqueOrThrow({ where: { playerId } });
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error: unknown) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && ['P2002', 'P2034'].includes(error.code)) {
        return this.db.currencyWallet.findUniqueOrThrow({ where: { playerId } });
      }
      throw error;
    }
  }

  private purchaseResult(purchase: { id: string; offerId: string; priceSc: number; items: Array<{ cosmeticId: string }> }, playerId: string, duplicate: boolean, tx: Prisma.TransactionClient | PrismaService = this.db) {
    return tx.currencyWallet.findUnique({ where: { playerId } }).then((wallet) => ({ status: 'SUCCESS', duplicate, purchase,
      price_sc: purchase.priceSc, wallet_balance: wallet?.balance ?? 0 }));
  }

  private defaultLoadout() { return { theme_id: 'theme_original', shape_pack_id: 'shape_classic', effect_pack_id: 'effect_default',
    sound_pack_id: 'sound_default', avatar_id: 'avatar_default', frame_id: 'frame_default', title_id: 'title_rookie', badge_ids: ['badge_rookie'] }; }

  private validateLoadout(raw: Record<string, unknown>) {
    const defaults = this.defaultLoadout();
    for (const [key, value] of Object.entries(defaults)) {
      if (key === 'badge_ids') continue;
      const id = raw[key];
      if (typeof id !== 'string' || !/^[a-z][a-z0-9_]{2,63}$/.test(id)) throw new ApiError(400, 'INVALID_LOADOUT', 'The loadout is invalid.');
      (defaults as Record<string, unknown>)[key] = id;
    }
    const badges = raw.badge_ids ?? defaults.badge_ids;
    if (!Array.isArray(badges) || badges.length > 3 || badges.some((id) => typeof id !== 'string' || !/^[a-z][a-z0-9_]{2,63}$/.test(id))) {
      throw new ApiError(400, 'INVALID_LOADOUT', 'The badges are invalid.');
    }
    defaults.badge_ids = [...new Set(badges as string[])];
    return defaults;
  }

  private loadoutIds(payload: ReturnType<EconomyService['defaultLoadout']>): string[] {
    return [payload.theme_id, payload.shape_pack_id, payload.effect_pack_id, payload.sound_pack_id,
      payload.avatar_id, payload.frame_id, payload.title_id, ...payload.badge_ids];
  }
}

@Controller('cosmetics')
@UseGuards(AuthGuard)
class CosmeticsController {
  constructor(private readonly economy: EconomyService) {}
  @Get('catalog') catalog() { return this.economy.catalog(); }
  @Get('catalog/:id') item(@Param('id') id: string) { return this.economy.catalog(id); }
  @Get('inventory') inventory(@CurrentPlayer() player: AuthenticatedPlayer) { return this.economy.inventory(player.id); }
  @Get('loadout') loadout(@CurrentPlayer() player: AuthenticatedPlayer) { return this.economy.loadout(player.id); }
  @Patch('loadout') updateLoadout(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: LoadoutDto) { return this.economy.updateLoadout(player.id, body); }
}

@Controller('economy')
@UseGuards(AuthGuard)
class EconomyController {
  constructor(private readonly economy: EconomyService) {}
  @Get('wallet') wallet(@CurrentPlayer() player: AuthenticatedPlayer) { return this.economy.wallet(player.id); }
  @Get('transactions') transactions(@CurrentPlayer() player: AuthenticatedPlayer, @Query('limit') limit?: string) {
    return this.economy.transactions(player.id, Number(limit ?? 50));
  }
}

@Controller('shop')
@UseGuards(AuthGuard)
class ShopController {
  constructor(private readonly economy: EconomyService) {}
  @Get('offers') offers() { return this.economy.offers(); }
  @Get('bundles') bundles() { return this.economy.bundles(); }
  @Get('bundles/:id') bundle(@Param('id') id: string) { return this.economy.bundles(id); }
  @Post('purchases') purchase(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PurchaseDto) { return this.economy.purchase(player.id, body); }
  @Get('purchases/:id') purchaseById(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) { return this.economy.purchaseById(player.id, id); }
}

@Module({ controllers: [CosmeticsController, EconomyController, ShopController], providers: [EconomyService] })
export class EconomyModule {}

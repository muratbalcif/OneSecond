import { Injectable, Optional } from '@nestjs/common';
import { LiveConfigService } from './live-config.service';
import { economyPolicy } from './live-config';
import { Prisma } from '@prisma/client';
import { activeSuspension } from '../auth/suspension';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { raiseNotification } from '../notifications/outbox';
import { maskEmail, type AdminActor } from './admin-context';
import { AdminAuditService } from './admin-audit.service';
import { can } from './permissions';
import { levelFor } from '../leaderboards/leaderboards.service';

const totalXp = (snapshot: unknown) =>
  Math.max(0, Number((snapshot as { profile?: { total_xp?: unknown } } | null)?.profile?.total_xp) || 0);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PUBLIC_CODE = /^OS-[A-HJ-NP-Z2-9]{6}$/;

export interface PlayerSearch {
  q?: string; status?: 'active' | 'suspended' | 'deleting'; league?: string; platform?: string;
  account?: 'registered' | 'guest'; sort?: 'created_desc' | 'created_asc';
  registered_from?: string; registered_to?: string; active_from?: string; active_to?: string;
  cursor?: string; limit?: number;
}

/** Sections of the player detail view (GET /admin/players/:id/<section>). Each is bounded to 50 rows. */
export const PLAYER_SECTIONS = [
  'progression', 'wallet', 'cosmetics', 'purchases', 'ranked', 'seasons', 'games', 'social', 'devices', 'notifications', 'moderation',
] as const;
export type PlayerSection = typeof PLAYER_SECTIONS[number];

@Injectable()
export class AdminPlayersService {
  constructor(
    private readonly db: PrismaService, private readonly config: Config, private readonly audit: AdminAuditService,
    @Optional() private readonly live?: LiveConfigService,
  ) {}

  async search(actor: AdminActor, query: PlayerSearch) {
    const take = Math.min(100, Math.max(1, query.limit ?? 25));
    const now = new Date();
    const and: Prisma.PlayerWhereInput[] = [];
    const q = query.q?.trim();
    if (q) {
      if (UUID.test(q)) and.push({ id: q.toLowerCase() });
      else if (PUBLIC_CODE.test(q.toUpperCase())) and.push({ publicCode: q.toUpperCase() });
      else if (q.includes('@')) {
        if (!can(actor.role, 'players.pii')) throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'E-mail search needs players.pii.');
        and.push({ credential: { recoveryEmail: { equals: q, mode: 'insensitive' } } });
      } else {
        const prefix = q.toLowerCase().slice(0, 24);
        and.push({ OR: [{ credential: { normalizedUsername: { startsWith: prefix } } }, { profile: { displayName: { startsWith: q, mode: 'insensitive' } } }] });
      }
    }
    if (query.status === 'deleting') and.push({ deletingAt: { not: null } });
    if (query.status === 'active') and.push({ deletingAt: null, suspensions: { none: activeSuspension(now) } });
    if (query.status === 'suspended') and.push({ suspensions: { some: activeSuspension(now) } });
    if (query.account === 'registered') and.push({ credential: { isNot: null } });
    if (query.account === 'guest') and.push({ credential: { is: null } });
    if (query.league) and.push({ rankedRating: { league: query.league } });
    if (query.platform) and.push({ devices: { some: { platform: query.platform } } });
    if (query.registered_from || query.registered_to) {
      and.push({ createdAt: { ...(query.registered_from ? { gte: new Date(query.registered_from) } : {}), ...(query.registered_to ? { lt: new Date(query.registered_to) } : {}) } });
    }
    if (query.active_from || query.active_to) {
      and.push({ engagementState: { lastActiveAt: { ...(query.active_from ? { gte: new Date(query.active_from) } : {}), ...(query.active_to ? { lt: new Date(query.active_to) } : {}) } } });
    }
    const rows = await this.db.player.findMany({
      where: { AND: and }, orderBy: query.sort === 'created_asc' ? [{ createdAt: 'asc' }, { id: 'asc' }] : [{ createdAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor && UUID.test(query.cursor) ? { cursor: { id: query.cursor }, skip: 1 } : {}),
      select: {
        id: true, publicCode: true, createdAt: true, deletingAt: true,
        profile: { select: { displayName: true, country: true } },
        credential: { select: { username: true, recoveryEmail: true, lastLoginAt: true } },
        rankedRating: { select: { league: true, ratingPoints: true } },
        engagementState: { select: { lastActiveAt: true } },
        currencyWallet: { select: { balance: true } },
        // shortcut: reads the whole progression snapshot for <=100 rows; move total_xp to a column if lists get slow.
        progression: { select: { snapshot: true } },
        suspensions: { where: activeSuspension(now), select: { kind: true, endsAt: true }, take: 1 },
      },
    });
    if (q?.includes('@')) {
      await this.audit.record(actor, { action: 'PLAYER_PII_SEARCH', targetType: 'PLAYER', next: { matches: Math.min(rows.length, take) } });
    }
    const pii = can(actor.role, 'players.pii');
    const items = rows.slice(0, take).map((row) => ({
      id: row.id, public_code: row.publicCode, synthetic: false,
      display_name: row.profile?.displayName ?? null, username: row.credential?.username ?? null,
      email: row.credential?.recoveryEmail ? (pii ? row.credential.recoveryEmail : maskEmail(row.credential.recoveryEmail)) : null,
      country: row.profile?.country ?? null, account: row.credential ? 'username' : 'guest_or_firebase',
      total_xp: totalXp(row.progression?.snapshot), level: levelFor(totalXp(row.progression?.snapshot)),
      sc_balance: row.currencyWallet?.balance ?? 0,
      league: row.rankedRating?.league ?? null, rating_points: row.rankedRating?.ratingPoints ?? null,
      created_at: row.createdAt, last_active_at: row.engagementState?.lastActiveAt ?? null,
      last_login_at: row.credential?.lastLoginAt ?? null,
      status: row.deletingAt ? 'deleting' : row.suspensions[0] ? 'suspended' : 'active',
      suspension: row.suspensions[0] ?? null,
    }));
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
  }

  async detail(actor: AdminActor, playerId: string) {
    const id = this.uuid(playerId);
    const row = await this.db.player.findUnique({
      where: { id },
      select: {
        id: true, publicCode: true, createdAt: true, deletingAt: true,
        profile: true,
        credential: { select: { username: true, recoveryEmail: true, recoveryEmailVerifiedAt: true, lastLoginAt: true, createdAt: true } },
        rankedRating: { select: { ratingPoints: true, league: true, highestRatingPoints: true, highestLeague: true, totalMatches: true, bestScore: true } },
        currencyWallet: { select: { balance: true, revision: true } },
        engagementState: { select: { lastActiveAt: true, timezone: true, locale: true } },
        duelStats: true,
        aiStats: true,
        onlineDailyStreak: true,
        suspensions: { orderBy: { createdAt: 'desc' }, take: 10 },
        _count: { select: { achievements: true, cosmeticEntitlements: true, competitiveRuns: true, devices: true, reportsAgainst: true } },
      },
    });
    if (!row) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
    const pii = can(actor.role, 'players.pii');
    await this.audit.record(actor, { action: pii ? 'PLAYER_VIEWED_PII' : 'PLAYER_VIEWED', targetType: 'PLAYER', targetId: id });
    return {
      id: row.id, public_code: row.publicCode, synthetic: false, created_at: row.createdAt, deleting_at: row.deletingAt,
      status: row.deletingAt ? 'deleting' : row.suspensions.some((s) => isActive(s)) ? 'suspended' : 'active',
      profile: row.profile,
      account: row.credential ? {
        type: 'username', username: row.credential.username, last_login_at: row.credential.lastLoginAt, created_at: row.credential.createdAt,
        recovery_email: row.credential.recoveryEmail ? (pii ? row.credential.recoveryEmail : maskEmail(row.credential.recoveryEmail)) : null,
        recovery_email_verified: Boolean(row.credential.recoveryEmailVerifiedAt),
      } : { type: 'guest_or_firebase' },
      ranked: row.rankedRating, wallet: row.currencyWallet, engagement: row.engagementState,
      duels: row.duelStats, ai_battle: row.aiStats, daily_streak: row.onlineDailyStreak,
      suspensions: row.suspensions, counts: row._count,
      sections: PLAYER_SECTIONS,
    };
  }

  async section(actor: AdminActor, playerId: string, section: PlayerSection) {
    const id = this.uuid(playerId);
    await this.mustPlayer(id);
    const take = 50;
    const desc = { orderBy: { createdAt: 'desc' as const }, take };
    switch (section) {
      case 'progression': {
        const [progression, achievements, entitlements, xp] = await Promise.all([
          this.db.playerProgression.findUnique({ where: { playerId: id }, select: { revision: true, snapshot: true } }),
          this.db.playerAchievement.findMany({ where: { playerId: id }, orderBy: { unlockedAt: 'desc' }, take: 200 }),
          this.db.playerEntitlement.findMany({ where: { playerId: id }, take: 200 }),
          this.db.progressionTransaction.findMany({ where: { playerId: id }, ...desc, select: { id: true, kind: true, createdAt: true } }),
        ]);
        return { progression, achievements, entitlements, transactions: xp };
      }
      case 'wallet': {
        const [wallet, ledger] = await Promise.all([
          this.db.currencyWallet.findUnique({ where: { playerId: id } }),
          this.db.currencyTransaction.findMany({ where: { playerId: id }, ...desc }),
        ]);
        return { wallet, ledger };
      }
      case 'cosmetics':
        return {
          entitlements: await this.db.cosmeticEntitlement.findMany({ where: { playerId: id }, orderBy: { acquiredAt: 'desc' }, take: 200 }),
          loadout: await this.db.cosmeticLoadout.findUnique({ where: { playerId: id } }),
        };
      case 'purchases':
        if (!can(actor.role, 'purchases.read')) throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'Purchases need purchases.read.');
        return {
          // References only: store purchase tokens and receipts are never stored here and never returned.
          purchases: await this.db.monetizationPurchase.findMany({ where: { playerId: id }, ...desc }),
          entitlements: await this.db.monetizationEntitlement.findMany({ where: { playerId: id }, orderBy: { grantedAt: 'desc' }, take }),
          shop_purchases: await this.db.shopPurchase.findMany({ where: { playerId: id }, ...desc }),
          rewarded_ads: await this.db.rewardedAdGrant.findMany({ where: { playerId: id }, ...desc }),
        };
      case 'ranked':
        return {
          rating: await this.db.rankedRating.findUnique({ where: { playerId: id } }),
          events: await this.db.rankedRatingEvent.findMany({ where: { playerId: id }, ...desc }),
          corrections: await this.db.rankedRatingCorrection.findMany({ where: { playerId: id }, ...desc }),
        };
      case 'seasons':
        return {
          ratings: await this.db.seasonPlayerRating.findMany({ where: { playerId: id }, orderBy: { createdAt: 'desc' }, take }),
          rewards: await this.db.seasonReward.findMany({ where: { playerId: id }, take }),
        };
      case 'games':
        return {
          competitive_runs: await this.db.competitiveRun.findMany({
            where: { playerId: id }, orderBy: { issuedAt: 'desc' }, take,
            select: { id: true, partition: true, status: true, issuedAt: true, score: { select: { score: true, acceptedAt: true } } },
          }),
          daily: await this.db.dailyCompetitionCompletion.findMany({ where: { playerId: id }, orderBy: { completedAt: 'desc' }, take }),
          ai_matches: await this.db.matchSession.findMany({
            where: { OR: [{ playerAId: id }, { playerBId: id }] }, orderBy: { createdAt: 'desc' }, take,
          }),
        };
      case 'social':
        return {
          friends: await this.db.friendship.count({ where: { OR: [{ lowId: id }, { highId: id }] } }),
          friend_requests: await this.db.friendRequest.findMany({ where: { OR: [{ senderId: id }, { recipientId: id }] }, ...desc }),
          duels: await this.db.duel.findMany({ where: { OR: [{ creatorId: id }, { inviteeId: id }] }, ...desc }),
          blocks_issued: await this.db.playerBlock.count({ where: { blockerId: id } }),
          blocks_received: await this.db.playerBlock.count({ where: { blockedId: id } }),
        };
      case 'devices':
        return {
          // Device summary without push tokens (presence only).
          devices: (await this.db.playerDevice.findMany({ where: { playerId: id }, orderBy: { lastSeenAt: 'desc' }, take: 20 })).map((d) => ({
            installation_id: d.deviceId, platform: d.platform, app_version: d.appVersion, build_number: d.buildNumber, locale: d.locale,
            timezone: d.timezone, permission: d.permission, push_enabled: d.pushEnabled, has_push_token: Boolean(d.pushToken),
            last_seen_at: d.lastSeenAt, created_at: d.createdAt,
          })),
          sessions: { supported: false, note: 'Per-session analytics are not sent to the server; see last_seen_at and last_login_at.' },
        };
      case 'notifications':
        return {
          preferences: (await this.db.playerSettings.findUnique({ where: { playerId: id }, select: { values: true } }))?.values ?? {},
          inbox: await this.db.socialNotification.findMany({ where: { playerId: id }, ...desc }),
          deliveries: await this.db.notificationDeliveryEvent.findMany({ where: { playerId: id }, ...desc }),
        };
      case 'moderation':
        if (!can(actor.role, 'moderation.read')) throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'Moderation history needs moderation.read.');
        return {
          suspensions: await this.db.playerSuspension.findMany({ where: { playerId: id }, ...desc }),
          reports_against: await this.db.playerReport.findMany({ where: { targetId: id }, ...desc }),
          reports_filed: await this.db.playerReport.count({ where: { reporterId: id } }),
          notes: await this.db.adminNote.findMany({ where: { targetType: 'PLAYER', targetId: id }, ...desc }),
          admin_actions: await this.db.adminAuditLog.findMany({ where: { targetType: 'PLAYER', targetId: id }, ...desc }),
        };
    }
  }

  // --- Mutations (all audited inside the same transaction) ---

  async suspend(actor: AdminActor, playerId: string, input: { kind: 'TEMPORARY' | 'PERMANENT'; reason: string; ends_at?: string; confirm?: string }) {
    const id = this.uuid(playerId);
    if (input.kind === 'PERMANENT' && !can(actor.role, 'players.suspend.permanent')) {
      throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'Permanent suspension needs players.suspend.permanent.');
    }
    if (input.kind==='PERMANENT' && input.confirm!==id) {
      throw new ApiError(409,'CONFIRMATION_REQUIRED','Confirm the player ID before applying a permanent suspension.');
    }
    if (input.reason.trim().length<3) throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
    const endsAt = input.kind === 'TEMPORARY' ? new Date(input.ends_at ?? '') : null;
    if (input.kind === 'TEMPORARY' && (!endsAt || Number.isNaN(endsAt.getTime()) || endsAt <= new Date()
      || endsAt.getTime() - Date.now() > 365 * 86_400_000)) {
      throw new ApiError(400, 'INVALID_SUSPENSION_END', 'Temporary suspensions need ends_at within the next 365 days.');
    }
    return this.db.$transaction(async (tx) => {
      await this.lockPlayer(tx, id);
      const active = await tx.playerSuspension.findFirst({ where: { playerId: id, ...activeSuspension() } });
      if (active) throw new ApiError(409, 'ALREADY_SUSPENDED', 'The player already has an active suspension.');
      const row = await tx.playerSuspension.create({ data: { playerId: id, kind: input.kind, reason: input.reason, actorId: actor.actorId, endsAt } });
      // Ends open sessions for username accounts too (custom tokens carry the token version).
      await tx.playerCredential.updateMany({ where: { playerId: id }, data: { tokenVersion: { increment: 1 } } });
      await tx.matchTicket.updateMany({ where: { playerId: id, state: 'SEARCHING' }, data: { state: 'CANCELLED' } });
      await this.audit.record(actor, { action: `PLAYER_SUSPENDED_${input.kind}`, targetType: 'PLAYER', targetId: id, previous: null, next: row, reason: input.reason }, tx);
      return { suspension: row };
    });
  }

  async unsuspend(actor: AdminActor, playerId: string, reason: string) {
    const id = this.uuid(playerId);
    return this.db.$transaction(async (tx) => {
      await this.lockPlayer(tx, id);
      const active = await tx.playerSuspension.findFirst({ where: { playerId: id, ...activeSuspension() } });
      if (!active) throw new ApiError(409, 'NOT_SUSPENDED', 'The player has no active suspension.');
      if (active.kind === 'PERMANENT' && !can(actor.role, 'players.suspend.permanent')) {
        throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'Lifting a permanent suspension needs players.suspend.permanent.');
      }
      const row = await tx.playerSuspension.update({ where: { id: active.id }, data: { liftedAt: new Date(), liftedBy: actor.actorId, liftReason: reason } });
      await this.audit.record(actor, { action: 'PLAYER_UNSUSPENDED', targetType: 'PLAYER', targetId: id, previous: active, next: row, reason }, tx);
      return { suspension: row };
    });
  }

  /** Username accounts: bump the token version (existing OS-28 mechanism). Guest-only accounts cannot be revoked safely. */
  async revokeSessions(actor: AdminActor, playerId: string, reason: string) {
    const id = this.uuid(playerId);
    return this.db.$transaction(async (tx) => {
      const credential = await tx.playerCredential.findUnique({ where: { playerId: id }, select: { tokenVersion: true } });
      if (!credential) {
        throw new ApiError(409, 'REVOKE_UNSUPPORTED_GUEST', 'Guest accounts have no re-login path; suspend the account instead.');
      }
      const updated = await tx.playerCredential.update({ where: { playerId: id }, data: { tokenVersion: { increment: 1 } }, select: { tokenVersion: true } });
      await this.audit.record(actor, { action: 'PLAYER_SESSIONS_REVOKED', targetType: 'PLAYER', targetId: id, previous: credential, next: updated, reason }, tx);
      return { revoked: true };
    });
  }

  /**
   * SC grant (amount > 0) or compensating correction (amount < 0) through the existing wallet ledger.
   * Ledger id `admin:<keyId>:<idempotency key>` makes a retried request a no-op even past the idempotency window.
   */
  async adjustWallet(actor: AdminActor, playerId: string, input: { amount: number; reason: string; kind: 'GRANT' | 'CORRECTION'; reference?: string }, idempotencyKey: string) {
    const id = this.uuid(playerId);
    const amount = input.amount;
    const limits = economyPolicy(this.live?.current('economy').payload ?? {}, this.config).admin_limits;
    if (!Number.isInteger(amount) || amount === 0 || Math.abs(amount) > limits.max_grant_sc) {
      throw new ApiError(400, 'INVALID_AMOUNT', `Amount must be a non-zero integer up to ${limits.max_grant_sc}.`);
    }
    if (input.kind === 'GRANT' && amount < 0) throw new ApiError(400, 'INVALID_AMOUNT', 'Grants are positive; use a correction to remove SC.');
    if (input.kind === 'CORRECTION' && !can(actor.role, 'economy.correct')) throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'Corrections need economy.correct.');
    if (Math.abs(amount) > limits.large_grant_sc && !can(actor.role, 'economy.grant.large')) {
      throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', `Amounts above ${limits.large_grant_sc} SC need economy.grant.large.`);
    }
    const ledgerId = `admin:${actor.keyId}:${idempotencyKey}`.slice(0, 180);
    return this.db.$transaction(async (tx) => {
      await this.lockPlayer(tx, id);
      await tx.currencyWallet.upsert({ where: { playerId: id }, create: { playerId: id, balance: 0 }, update: {} });
      const [wallet] = await tx.$queryRaw<{ balance: number; revision: number }[]>`
        SELECT "balance", "revision" FROM "CurrencyWallet" WHERE "playerId" = ${id}::uuid FOR UPDATE`;
      const replay = await tx.currencyTransaction.findUnique({ where: { playerId_id: { playerId: id, id: ledgerId } } });
      if (replay) return { duplicate: true, balance: wallet!.balance, transaction: replay };
      if (wallet!.balance + amount < 0) throw new ApiError(409, 'INSUFFICIENT_BALANCE', 'The correction would make the balance negative.');
      const transaction = await tx.currencyTransaction.create({
        data: {
          id: ledgerId, playerId: id, transactionType: amount > 0 ? 'CREDIT' : 'DEBIT', amount: Math.abs(amount),
          sourceType: input.kind === 'GRANT' ? 'ADMIN_GRANT' : 'ADMIN_CORRECTION', sourceId: (input.reference ?? actor.actorId).slice(0, 180),
        },
      });
      const updated = await tx.currencyWallet.update({
        where: { playerId: id }, data: { balance: { increment: amount }, revision: { increment: 1 } }, select: { balance: true, revision: true },
      });
      await this.audit.record(actor, {
        action: input.kind === 'GRANT' ? 'WALLET_GRANT' : 'WALLET_CORRECTION', targetType: 'PLAYER', targetId: id,
        previous: wallet, next: { ...updated, amount, ledger_id: ledgerId }, reason: input.reason,
      }, tx);
      return { duplicate: false, balance: updated.balance, transaction };
    });
  }

  async grantCosmetic(actor: AdminActor, playerId: string, cosmeticId: string, reason: string) {
    const id = this.uuid(playerId);
    return this.db.$transaction(async (tx) => {
      await this.lockPlayer(tx, id);
      const item = await tx.cosmeticCatalogItem.findUnique({ where: { id: cosmeticId } });
      if (!item) throw new ApiError(404, 'COSMETIC_NOT_FOUND', 'The cosmetic is not in the catalog.');
      const existing = await tx.cosmeticEntitlement.findUnique({ where: { playerId_cosmeticId: { playerId: id, cosmeticId } } });
      if (existing) return { duplicate: true, entitlement: existing };
      const entitlement = await tx.cosmeticEntitlement.create({
        data: { playerId: id, cosmeticId, acquisitionSource: 'ADMIN_GRANT', sourceTransactionId: `admin:${actor.actorId}`.slice(0, 180), catalogVersion: item.catalogVersion },
      });
      await this.audit.record(actor, { action: 'COSMETIC_GRANTED', targetType: 'PLAYER', targetId: id, next: entitlement, reason }, tx);
      return { duplicate: false, entitlement };
    });
  }

  /** Only administrative grants can be revoked here; purchased, earned and season cosmetics are never removed. */
  async revokeCosmetic(actor: AdminActor, playerId: string, cosmeticId: string, reason: string) {
    const id = this.uuid(playerId);
    return this.db.$transaction(async (tx) => {
      await this.lockPlayer(tx, id);
      const existing = await tx.cosmeticEntitlement.findUnique({ where: { playerId_cosmeticId: { playerId: id, cosmeticId } } });
      if (!existing) throw new ApiError(404, 'ENTITLEMENT_NOT_FOUND', 'The player does not own this cosmetic.');
      if (existing.acquisitionSource !== 'ADMIN_GRANT') {
        throw new ApiError(409, 'NOT_ADMIN_GRANT', 'Only administrative cosmetic grants can be revoked.');
      }
      await tx.cosmeticEntitlement.delete({ where: { playerId_cosmeticId: { playerId: id, cosmeticId } } });
      await this.audit.record(actor, { action: 'COSMETIC_REVOKED', targetType: 'PLAYER', targetId: id, previous: existing, reason }, tx);
      return { revoked: true };
    });
  }

  /** Inbox + push through OS-40 (respects the player's category preference, quiet hours and the kill switch). */
  async notify(actor: AdminActor, playerId: string, input: { title_en: string; body_en: string; title_tr: string; body_tr: string; reason: string }, idempotencyKey: string) {
    const id = this.uuid(playerId);
    await this.mustPlayer(id);
    return this.db.$transaction(async (tx) => {
      const queued = await raiseNotification(tx, id, 'SUPPORT_MESSAGE', `admin:${actor.keyId}:${idempotencyKey}`.slice(0, 160), {
        title_en: input.title_en, body_en: input.body_en, title_tr: input.title_tr, body_tr: input.body_tr,
      });
      await this.audit.record(actor, { action: 'PLAYER_NOTIFIED', targetType: 'PLAYER', targetId: id, next: { title_en: input.title_en }, reason: input.reason }, tx);
      return { queued };
    });
  }

  async addNote(actor: AdminActor, targetType: 'PLAYER' | 'REPORT', targetId: string, body: string, reason?: string) {
    if (targetType === 'PLAYER') await this.mustPlayer(this.uuid(targetId));
    return this.db.$transaction(async (tx) => {
      if (targetType==='REPORT') {
        const [report] = await tx.$queryRaw<{id:string}[]>`SELECT id FROM "PlayerReport" WHERE id=${targetId}::uuid FOR UPDATE`;
        if (!report) throw new ApiError(404,'REPORT_NOT_FOUND','Report not found.');
        if (!reason || reason.trim().length<3) throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
      }
      const note = await tx.adminNote.create({ data: { targetType, targetId, body, actorId: actor.actorId } });
      await this.audit.record(actor, { action: 'NOTE_ADDED', targetType, targetId, next: { note_id: note.id }, reason }, tx);
      return note;
    });
  }

  async deletionRequests(cursor?: string) {
    const rows = await this.db.player.findMany({
      where: { deletingAt: { not: null } }, orderBy: [{ deletingAt: 'asc' }, { id: 'asc' }], take: 51,
      ...(cursor && UUID.test(cursor) ? { cursor: { id: cursor }, skip: 1 } : {}),
      select: { id: true, publicCode: true, deletingAt: true, createdAt: true, identity: { select: { playerId: true } } },
    });
    const items = rows.slice(0, 50).map((row) => ({
      id: row.id, public_code: row.publicCode, requested_at: row.deletingAt, created_at: row.createdAt,
      // Identity present = Firebase user deletion has not completed yet; the existing retry job finishes it.
      state: row.identity ? 'PENDING_FIREBASE_DELETION' : 'FINALIZING',
    }));
    return { items, next_cursor: rows.length > 50 ? items[items.length - 1]?.id ?? null : null };
  }

  /** Account deletion is player-initiated and irreversible; admins can only record a review outcome. */
  async reviewDeletion(actor: AdminActor, playerId: string, decision: 'ACKNOWLEDGED' | 'ESCALATED', reason: string) {
    const id = this.uuid(playerId);
    const row = await this.db.player.findUnique({ where: { id }, select: { deletingAt: true } });
    if (!row?.deletingAt) throw new ApiError(404, 'DELETION_REQUEST_NOT_FOUND', 'No pending deletion request for this player.');
    await this.audit.record(actor, { action: `DELETION_${decision}`, targetType: 'PLAYER', targetId: id, reason });
    return { player_id: id, decision };
  }

  private uuid(value: string): string {
    if (!UUID.test(value)) throw new ApiError(400, 'INVALID_PLAYER_ID', 'Player id must be a UUID.');
    return value.toLowerCase();
  }

  private async mustPlayer(id: string) {
    const row = await this.db.player.findUnique({ where: { id }, select: { id: true } });
    if (!row) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
    return row;
  }

  /** Serialises concurrent admin mutations on one player. */
  private async lockPlayer(tx: Prisma.TransactionClient, id: string) {
    const rows = await tx.$queryRaw<{ id: string }[]>`SELECT "id" FROM "Player" WHERE "id" = ${id}::uuid FOR UPDATE`;
    if (!rows.length) throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
  }
}

function isActive(s: { liftedAt: Date | null; startsAt: Date; endsAt: Date | null }, now = new Date()) {
  return !s.liftedAt && s.startsAt <= now && (!s.endsAt || s.endsAt > now);
}

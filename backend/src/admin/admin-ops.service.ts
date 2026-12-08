import { createHash } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { Feature } from '../common/features';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { AD_REWARD_RULES, CURRENCY_REWARDS_PER_DAY } from '../monetization/admob-ssv';
import { CampaignService, type CampaignInput } from '../notifications/campaign.service';
import { raiseNotification } from '../notifications/outbox';
import { CATALOG } from '../notifications/catalog';
import { DEFAULT_SEASON_RULES } from '../seasons/season-config';
import type { AdminActor } from './admin-context';
import { AdminAuditService } from './admin-audit.service';
import { ADS_KILLED, AUTOMATED_TYPES, TEMPLATE_MAX_LENGTH, economyPolicy, withDependents } from './live-config';
import { LiveConfigService } from './live-config.service';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const REPORT_STATUSES = ['PENDING', 'IN_REVIEW', 'ACTIONED', 'DISMISSED'] as const;

function page<T extends { id: string }>(rows: T[], take: number) {
  const items = rows.slice(0, take);
  return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
}

function reportAuditState(row: {reviewStatus:string;priority:string;assignedTo:string|null;resolution:string|null; evidence: Prisma.JsonValue}) {
  return {status:row.reviewStatus,priority:row.priority,assigned_to:row.assignedTo,resolution:row.resolution,
    evidence_count:Array.isArray(row.evidence)?row.evidence.length:0};
}

@Injectable()
export class AdminOpsService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly audit: AdminAuditService,
    private readonly live: LiveConfigService,
    private readonly campaigns: CampaignService,
  ) {}

  // ---------------- Economy ----------------

  /** Effective rewards: the published economy policy over the code defaults; env grant limits stay the ceiling. */
  economyConfig() {
    const policy = economyPolicy(this.live.current('economy').payload, this.config);
    return {
      daily_challenge: { completion_sc: policy.daily_completion_sc, streak_milestones: policy.streak_milestones },
      season_rewards_default: { min_verified_matches: DEFAULT_SEASON_RULES.minVerifiedMatches, by_league: DEFAULT_SEASON_RULES.byLeague },
      duel_rewards: policy.duel,
      rewarded_ads: { rules: AD_REWARD_RULES, currency_rewards_per_day: CURRENCY_REWARDS_PER_DAY, live_policy: this.live.current('ads') },
      admin_limits: policy.admin_limits,
      env_limits: { large_grant_sc: this.config.adminLargeGrantSc, max_grant_sc: this.config.adminMaxGrantSc },
      code_defaults: economyPolicy({}, this.config),
      live_policy: this.live.current('economy'),
    };
  }

  async transactions(query: { player_id?: string; source_type?: string; from?: string; to?: string; cursor?: string; limit?: number }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const rows = await this.db.currencyTransaction.findMany({
      where: {
        ...(query.player_id && UUID.test(query.player_id) ? { playerId: query.player_id } : {}),
        ...(query.source_type ? { sourceType: query.source_type } : {}),
        createdAt: { gte: query.from ? new Date(query.from) : new Date(Date.now() - 7 * 86_400_000), ...(query.to ? { lt: new Date(query.to) } : {}) },
        ...(query.cursor ? { createdAt: { lt: new Date(query.cursor) } } : {}),
      },
      orderBy: { createdAt: 'desc' }, take: take + 1,
    });
    const items = rows.slice(0, take);
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.createdAt.toISOString() ?? null : null };
  }

  async cosmeticCatalog() {
    return {
      items: await this.db.cosmeticCatalogItem.findMany({ orderBy: [{ category: 'asc' }, { sortOrder: 'asc' }] }),
      bundles: await this.db.shopBundle.findMany({ include: { items: true } }),
    };
  }

  /** Optimistic concurrency on catalogVersion; every change bumps it so stale shop purchases are refused (409). */
  async updateCosmetic(actor: AdminActor, id: string, input: { expected_catalog_version: number; price_sc?: number; enabled?: boolean; sort_order?: number; reason: string }) {
    if (input.price_sc !== undefined && (!Number.isInteger(input.price_sc) || input.price_sc < 0 || input.price_sc > 100_000)) {
      throw new ApiError(400, 'INVALID_PRICE', 'price_sc must be 0-100000.');
    }
    return this.db.$transaction(async (tx) => {
      const before = await tx.cosmeticCatalogItem.findUnique({ where: { id } });
      if (!before) throw new ApiError(404, 'COSMETIC_NOT_FOUND', 'The cosmetic is not in the catalog.');
      const moved = await tx.cosmeticCatalogItem.updateMany({
        where: { id, catalogVersion: input.expected_catalog_version },
        data: {
          ...(input.price_sc !== undefined ? { priceSc: input.price_sc } : {}),
          ...(input.enabled !== undefined ? { enabled: input.enabled } : {}),
          ...(input.sort_order !== undefined ? { sortOrder: input.sort_order } : {}),
          catalogVersion: { increment: 1 },
        },
      });
      if (!moved.count) throw new ApiError(409, 'CATALOG_VERSION_CONFLICT', 'The item changed; reload and retry.');
      const after = await tx.cosmeticCatalogItem.findUniqueOrThrow({ where: { id } });
      await this.audit.record(actor, { action: 'COSMETIC_CATALOG_UPDATED', targetType: 'COSMETIC', targetId: id, previous: before, next: after, reason: input.reason }, tx);
      return after;
    });
  }

  // ---------------- Purchases (MZG Studio is the verification + transaction authority) ----------------

  async purchases(query: { status?: string; platform?: string; player_id?: string; cursor?: string; limit?: number }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const rows = await this.db.monetizationPurchase.findMany({
      where: {
        ...(query.status ? { status: query.status } : {}), ...(query.platform ? { platform: query.platform } : {}),
        ...(query.player_id && UUID.test(query.player_id) ? { playerId: query.player_id } : {}),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor && UUID.test(query.cursor) ? { cursor: { id: query.cursor }, skip: 1 } : {}),
    });
    return page(rows, take);
  }

  async purchase(id: string) {
    if (!UUID.test(id)) throw new ApiError(400, 'INVALID_ID', 'Id must be a UUID.');
    const row = await this.db.monetizationPurchase.findUnique({ where: { id } });
    if (!row) throw new ApiError(404, 'PURCHASE_NOT_FOUND', 'Purchase not found.');
    const [entitlements, verifications, ledger] = await Promise.all([
      this.db.monetizationEntitlement.findMany({ where: { playerId: row.playerId, transactionId: row.transactionId } }),
      this.db.storePurchaseVerification.findMany({ where: { platform: row.platform, transactionId: row.transactionId }, orderBy: { createdAt: 'desc' }, take: 20 }),
      this.db.currencyTransaction.findMany({ where: { playerId: row.playerId, id: `iap:${row.transactionId}` } }),
    ]);
    return { purchase: row, entitlements, verifications, wallet_ledger: ledger, retry: 'Grants are re-sent by MZG Studio (signed, idempotent); Reflex Rush never re-verifies or grants on its own.' };
  }

  /** Rows that did not reach a terminal state, and store notifications that were never processed. */
  async reconciliation() {
    const stale = new Date(Date.now() - 15 * 60_000);
    return {
      stuck_purchases: await this.db.monetizationPurchase.findMany({ where: { status: { notIn: ['GRANTED', 'REVOKED'] }, createdAt: { lt: stale } }, orderBy: { createdAt: 'desc' }, take: 100 }),
      unprocessed_store_notifications: await this.db.storeNotification.findMany({ where: { processedAt: null, createdAt: { lt: stale } }, orderBy: { createdAt: 'desc' }, take: 100 }),
      failed_verifications_24h: await this.db.storePurchaseVerification.groupBy({ by: ['status', 'errorCode'], where: { createdAt: { gte: new Date(Date.now() - 86_400_000) }, status: { not: 'VERIFIED' } }, _count: { _all: true } }),
    };
  }

  // ---------------- Ads ----------------

  async adMetrics(from: Date, to: Date) {
    const grants = await this.db.rewardedAdGrant.groupBy({ by: ['rewardType', 'placementId', 'status'], where: { createdAt: { gte: from, lt: to } }, _count: { _all: true }, _sum: { rewardAmount: true } });
    return {
      policy: this.live.current('ads'),
      rewarded: { status: 'measured', source: 'RewardedAdGrant (AdMob SSV)', items: grants.map((row) => ({ reward_type: row.rewardType, placement: row.placementId, status: row.status, count: row._count._all, sc: row._sum.rewardAmount ?? 0 })) },
      requests: { status: 'unavailable', note: 'Client-side only; not reported to the server.' },
      impressions: { status: 'unavailable', note: 'Client-side only; see the AdMob console.' },
      failures: { status: 'unavailable', note: 'Client-side only.' },
      revenue: { status: 'unavailable', note: 'AdMob console only. Never estimated here.' },
    };
  }

  /** OS-43E.1 SSV transaction inspection: one row per verified Google callback (GRANTED or LIMIT_REACHED). */
  async adTransactions(query: { status?: string; reward_type?: string; player_id?: string; request_id?: string; cursor?: string; limit?: number }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const rows = await this.db.rewardedAdGrant.findMany({
      where: {
        ...(query.status ? { status: query.status } : {}), ...(query.reward_type ? { rewardType: query.reward_type } : {}),
        ...(query.player_id ? { playerId: query.player_id } : {}),
        ...(query.request_id ? { OR: [{ requestId: query.request_id }, { providerTransactionId: query.request_id }] } : {}),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor ? { cursor: { id: query.cursor }, skip: 1 } : {}),
    });
    const items = rows.slice(0, take).map((row) => ({
      id: row.id, player_id: row.playerId, request_id: row.requestId, provider_transaction_id: row.providerTransactionId,
      placement: row.placementId, reward_type: row.rewardType, reward_amount: row.rewardAmount, status: row.status,
      created_at: row.createdAt, granted_at: row.grantedAt,
    }));
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null,
      note: 'Duplicate callbacks are answered from the existing row and never stored twice; rejected callbacks are under ads/ssv-failures.' };
  }

  /** Rejected SSV callbacks by error code (measured on the server since OS-43E.1). */
  async adSsvFailures(days: number) {
    const since = new Date(Date.now() - Math.min(90, Math.max(1, days)) * 86_400_000);
    const rows = await this.db.adSsvRejection.groupBy({ by: ['code'], where: { createdAt: { gte: since } }, _count: { _all: true } });
    const outcomes = await this.db.rewardedAdGrant.groupBy({ by: ['status'], where: { createdAt: { gte: since } }, _count: { _all: true } });
    return {
      since, status: 'measured',
      rejected: rows.map((row) => ({ code: row.code, count: row._count._all })).sort((a, b) => b.count - a.count),
      accepted: Object.fromEntries(outcomes.map((row) => [row.status, row._count._all])),
      note: 'Rejections are recorded from the OS-43E.1 deployment onwards; earlier failures were not stored.',
    };
  }

  /** Ledger consistency for ad rewards. Both lists should be empty; anything here needs manual review. */
  async adReconciliation() {
    const since = new Date(Date.now() - 30 * 86_400_000);
    const grantedWithoutLedger = await this.db.$queryRaw<Array<{ id: string; playerId: string; requestId: string; rewardAmount: number; createdAt: Date }>>`
      SELECT g."id", g."playerId", g."requestId", g."rewardAmount", g."createdAt" FROM "RewardedAdGrant" g
      LEFT JOIN "CurrencyTransaction" t ON t."playerId" = g."playerId" AND t."id" = 'ad:' || g."requestId"
      WHERE g."status" = 'GRANTED' AND g."createdAt" >= ${since} AND t."id" IS NULL ORDER BY g."createdAt" DESC LIMIT 100`;
    const ledgerWithoutGrant = await this.db.$queryRaw<Array<{ playerId: string; id: string; amount: number; createdAt: Date }>>`
      SELECT t."playerId", t."id", t."amount", t."createdAt" FROM "CurrencyTransaction" t
      LEFT JOIN "RewardedAdGrant" g ON g."requestId" = t."sourceId" AND g."playerId" = t."playerId" AND g."status" = 'GRANTED'
      WHERE t."sourceType" LIKE 'rewarded_ad_%' AND t."createdAt" >= ${since} AND g."id" IS NULL ORDER BY t."createdAt" DESC LIMIT 100`;
    return { window_days: 30, granted_without_ledger: grantedWithoutLedger, ledger_without_grant: ledgerWithoutGrant,
      consistent: grantedWithoutLedger.length === 0 && ledgerWithoutGrant.length === 0 };
  }

  /** Published policy vs what devices run. Clients do not report the policy version they applied, so that stays unavailable. */
  async adCompatibility() {
    const ads = this.live.current('ads');
    const rows = await this.db.playerDevice.groupBy({
      by: ['platform', 'appVersion'], where: { lastSeenAt: { gte: new Date(Date.now() - 30 * 86_400_000) } }, _count: { _all: true },
    });
    const minimum = ads.min_client_version;
    const meets = (version: string | null) => !minimum || (!!version && compareVersions(version, minimum) >= 0);
    return {
      published: { version: ads.version, published_at: ads.published_at, min_client_version: minimum, kill_switch: ads.payload.kill_switch === true },
      devices_30d: rows.map((row) => ({ platform: row.platform, app_version: row.appVersion, devices: row._count._all, meets_minimum: meets(row.appVersion) }))
        .sort((a, b) => b.devices - a.devices),
      applied_by_clients: { status: 'unavailable', note: 'The client applies the policy locally and does not report the version it applied.' },
    };
  }

  /** Emergency stop for every client ad surface. SSV keeps paying for ads already watched. Off restores the last pre-kill policy. */
  async adKillSwitch(actor: AdminActor, input: { active: boolean; reason: string }) {
    const current = this.live.current('ads');
    const killed = current.payload.kill_switch === true;
    if (killed === input.active) return { active: killed, version: current.version, changed: false };
    let result;
    if (input.active) {
      const draft = await this.live.createDraft('ads', { payload: { ...current.payload, ...ADS_KILLED },
        note: `ads kill switch on: ${input.reason}`.slice(0, 500), ...(current.min_client_version ? { min_client_version: current.min_client_version } : {}) }, actor.actorId);
      result = await this.live.publish('ads', draft.version, actor.actorId);
    } else {
      // Filtered in code: a JSON-path NOT would also drop versions that lack the key (SQL NULL).
      const recent = await this.db.liveConfigVersion.findMany({
        where: { domain: 'ads', status: { in: ['PUBLISHED', 'SUPERSEDED'] } }, orderBy: { version: 'desc' }, take: 100,
      });
      const restore = recent.find((row) => (row.payload as Record<string, unknown> | null)?.kill_switch !== true);
      if (restore) result = await this.live.rollback('ads', restore.version, actor.actorId, `ads kill switch off: ${input.reason}`.slice(0, 500));
      else {
        const draft = await this.live.createDraft('ads', { payload: {}, note: `ads kill switch off: ${input.reason}`.slice(0, 500) }, actor.actorId);
        result = await this.live.publish('ads', draft.version, actor.actorId);
      }
    }
    await this.audit.record(actor, { action: input.active ? 'ADS_KILL_SWITCH_ON' : 'ADS_KILL_SWITCH_OFF', targetType: 'CONFIG',
      targetId: `ads:v${result.published.version}`, previous: result.previous?.payload ?? null, next: result.published.payload, reason: input.reason });
    return { active: input.active, version: result.published.version, changed: true };
  }

  // ---------------- Notifications (OS-40) ----------------

  /** OS-43E.1 worker execution history (ticks that did work or failed). */
  async workerRuns(limit = 50) {
    return { items: await this.db.notificationWorkerRun.findMany({ orderBy: { startedAt: 'desc' }, take: Math.min(100, Math.max(1, limit)) }) };
  }

  /** Retry / dead-letter inspection. Payload text is not returned; only delivery metadata. */
  async outbox(query: { status?: string; kind?: string; campaign_id?: string; cursor?: string; limit?: number }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const rows = await this.db.pushOutbox.findMany({
      where: { status: query.status ?? 'DEAD', ...(query.kind ? { kind: query.kind } : {}), ...(query.campaign_id ? { campaignId: query.campaign_id } : {}) },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }], take: take + 1, ...(query.cursor ? { cursor: { id: query.cursor }, skip: 1 } : {}),
      select: { id: true, playerId: true, kind: true, status: true, attempts: true, lastError: true, campaignId: true,
        availableAt: true, expiresAt: true, sentAt: true, createdAt: true, updatedAt: true },
    });
    const counts = await this.db.pushOutbox.groupBy({ by: ['status'], _count: { _all: true } });
    const items = rows.slice(0, take);
    return { counts: Object.fromEntries(counts.map((row) => [row.status, row._count._all])), items,
      next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
  }

  /** Re-queues one DEAD or BLOCKED row. Delivery policy (preferences, quiet hours, caps) still applies at dispatch. */
  async outboxRetry(actor: AdminActor, id: string, reason: string) {
    const now = new Date();
    const moved = await this.db.pushOutbox.updateMany({
      where: { id, status: { in: ['DEAD', 'BLOCKED'] }, OR: [{ expiresAt: null }, { expiresAt: { gt: now } }] },
      data: { status: 'PENDING', attempts: 0, availableAt: now, lastError: null, lockedBy: null, lockedUntil: null },
    });
    if (!moved.count) throw new ApiError(409, 'OUTBOX_NOT_RETRYABLE', 'Only unexpired DEAD or BLOCKED notifications can be retried.');
    await this.audit.record(actor, { action: 'NOTIFICATION_RETRIED', targetType: 'NOTIFICATION', targetId: id, next: { status: 'PENDING' }, reason });
    return { id, status: 'PENDING' };
  }

  notificationSettings() {
    return {
      kill_switch_active: !this.config.enabled('FEATURE_PUSH_NOTIFICATIONS') && this.config.flags.FEATURE_PUSH_NOTIFICATIONS,
      worker_enabled: this.config.notificationWorkerEnabled,
      frequency: { max_daily_reminders: this.config.notificationMaxDailyReminders, max_weekly_engagement: this.config.notificationMaxWeeklyEngagement, min_interval_hours: this.config.notificationMinReminderIntervalHours },
      quiet_hours_default_minutes: { start: this.config.notificationQuietHoursStart, end: this.config.notificationQuietHoursEnd },
      retention_days: this.config.notificationRetentionDays,
      live_policy: this.live.current('notifications'),
      deploy_only: 'NOTIFICATION_* values are ceilings. The notifications live-config domain may only tighten frequency caps and pause automations; quiet hours and retention stages stay deployment settings.',
    };
  }

  templates() {
    const live = this.live.current('templates');
    const overrides = (live.payload.overrides ?? {}) as Record<string, Record<string, string>>;
    const policy = this.live.current('notifications');
    const automations = (policy.payload.automations ?? {}) as Record<string, boolean>;
    return {
      editable: true, max_length: TEMPLATE_MAX_LENGTH, published_version: live.version, policy_version: policy.version,
      note: 'Edit EN/TR text through the templates live-config domain (draft, preview, publish, rollback). Variables, destination and deep link are fixed per type; URLs are rejected.',
      items: Object.entries(CATALOG).map(([type, entry]) => ({
        type, category: entry.category, engagement: entry.engagement, push: entry.push, destination: entry.destination,
        entity_key: 'entityKey' in entry ? entry.entityKey : null, ttl_seconds: entry.ttlSeconds, code_version: entry.version,
        variables: [...new Set(Array.from(`${entry.text.en} ${entry.text.tr}`.matchAll(/\{(\w+)\}/g), (m) => m[1]))],
        text: entry.text, override: overrides[type] ?? null, editable: AUTOMATED_TYPES.includes(type),
        automation_enabled: AUTOMATED_TYPES.includes(type) ? automations[type] !== false : null,
      })),
    };
  }

  /** Emergency stop: runtime-disables push and everything that depends on it. Turning it off restores the env values. */
  async killSwitch(actor: AdminActor, input: { active: boolean; reason: string }) {
    const current = this.live.current('flags').payload.disabled;
    const disabled = new Set<Feature>(Array.isArray(current) ? current as Feature[] : []);
    const affected = withDependents(['FEATURE_PUSH_NOTIFICATIONS']);
    for (const flag of affected) {
      if (input.active) disabled.add(flag); else disabled.delete(flag);
    }
    const draft = await this.live.createDraft('flags', { payload: { disabled: [...disabled] }, note: `notification kill switch ${input.active ? 'on' : 'off'}: ${input.reason}`.slice(0, 500) }, actor.actorId);
    const result = await this.live.publish('flags', draft.version, actor.actorId);
    await this.audit.record(actor, { action: input.active ? 'NOTIFICATION_KILL_SWITCH_ON' : 'NOTIFICATION_KILL_SWITCH_OFF', targetType: 'CONFIG', targetId: `flags:v${draft.version}`, previous: result.previous?.payload ?? null, next: result.published.payload, reason: input.reason });
    return { active: input.active, flags: affected, version: draft.version };
  }

  campaignList() { return this.campaigns.list(); }

  async campaignPreview(actor: AdminActor, id: string) {
    const campaign = await this.campaigns.get(id);
    const preview = await this.campaigns.preview(id);
    await this.audit.record(actor, { action: 'CAMPAIGN_AUDIENCE_PREVIEWED', targetType: 'CAMPAIGN', targetId: id,
      next: { audience: preview.audience, revision: campaign.updatedAt.toISOString() } });
    return preview;
  }

  campaignMetrics(days: number) {
    this.config.require('FEATURE_NOTIFICATION_ANALYTICS');
    return this.campaigns.metrics(new Date(Date.now() - Math.min(90, Math.max(1, days)) * 86_400_000));
  }

  async campaignCreate(actor: AdminActor, input: CampaignInput) {
    this.config.require('FEATURE_NOTIFICATION_CAMPAIGNS');
    const row = await this.campaigns.create(input, actor.actorId);
    await this.audit.record(actor, { action: 'CAMPAIGN_CREATED', targetType: 'CAMPAIGN', targetId: row.id, next: { name: row.name, status: row.status } });
    return row;
  }

  /** Test sends go only to configured QA player ids (ADMIN_TEST_PLAYER_IDS). */
  async campaignTest(actor: AdminActor, id: string, playerId: string) {
    this.config.require('FEATURE_NOTIFICATION_CAMPAIGNS');
    if (!this.config.adminTestPlayerIds.includes(playerId.toLowerCase())) {
      throw new ApiError(403, 'NOT_A_TEST_PLAYER', 'Test notifications only go to ADMIN_TEST_PLAYER_IDS.');
    }
    const result = await this.campaigns.test(id, playerId.toLowerCase());
    await this.audit.record(actor, { action: 'CAMPAIGN_TEST_SENT', targetType: 'CAMPAIGN', targetId: id, next: { player_id: playerId } });
    return result;
  }

  /** ACTIVE (bulk send) needs confirm = campaign name, checked by CampaignService. */
  async campaignTransition(actor: AdminActor, id: string, to: string, confirm: string | undefined, reason: string) {
    this.config.require('FEATURE_NOTIFICATION_CAMPAIGNS');
    return this.campaigns.transition(id, to, confirm, async (tx, before, after) => {
      if (to === 'ACTIVE') {
        const preview = await tx.adminAuditLog.findFirst({ where: {
          actorId: actor.actorId, action: 'CAMPAIGN_AUDIENCE_PREVIEWED', targetType: 'CAMPAIGN', targetId: id,
          outcome: 'SUCCESS', createdAt: { gte: new Date(Date.now() - 300_000) },
          newState: { path: ['revision'], equals: before.updatedAt.toISOString() },
        }, select: { id: true } });
        if (!preview) throw new ApiError(409, 'CAMPAIGN_PREVIEW_REQUIRED', 'Preview this campaign audience again before activation.');
      }
      await this.audit.record(actor, { action: `CAMPAIGN_${to}`, targetType: 'CAMPAIGN', targetId: id,
        previous: { status: before.status }, next: { status: after.status }, reason }, tx);
    });
  }

  // ---------------- Moderation ----------------

  async reports(query: { status?: string; category?: string; priority?: string; target_id?: string; assigned_to?: string; cursor?: string; limit?: number }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const rows = await this.db.playerReport.findMany({
      where: {
        ...(query.status ? { reviewStatus: query.status } : {}), ...(query.category ? { category: query.category } : {}),
        ...(query.target_id && UUID.test(query.target_id) ? { targetId: query.target_id } : {}),
        ...(query.priority ? { priority: query.priority } : {}),
        ...(query.assigned_to ? { assignedTo: query.assigned_to } : {}),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor && UUID.test(query.cursor) ? { cursor: { id: query.cursor }, skip: 1 } : {}),
      include: { target: { select: { publicCode: true, profile: { select: { displayName: true } } } } },
    });
    return page(rows, take);
  }

  async report(id: string) {
    if (!UUID.test(id)) throw new ApiError(400, 'INVALID_ID', 'Id must be a UUID.');
    const row = await this.db.playerReport.findUnique({ where: { id }, include: { target: { select: { publicCode: true, profile: { select: { displayName: true } } } } } });
    if (!row) throw new ApiError(404, 'REPORT_NOT_FOUND', 'Report not found.');
    const [notes, targetReports, suspensions, history] = await Promise.all([
      this.db.adminNote.findMany({ where: { targetType: 'REPORT', targetId: id }, orderBy: { createdAt: 'desc' }, take: 50 }),
      this.db.playerReport.count({ where: { targetId: row.targetId } }),
      this.db.playerSuspension.findMany({ where: { playerId: row.targetId }, orderBy: { createdAt: 'desc' }, take: 10,
        select:{id:true,kind:true,createdAt:true,endsAt:true,liftedAt:true,appealStatus:true} }),
      this.db.adminAuditLog.findMany({where:{targetType:'REPORT',targetId:id},orderBy:[{createdAt:'desc'},{id:'desc'}],take:50,
        select:{id:true,action:true,actorId:true,actorRole:true,reason:true,createdAt:true}}),
    ]);
    return { report: row, notes, target_report_count: targetReports, target_suspensions: suspensions, history };
  }

  async updateReport(actor: AdminActor, id: string, input: { status?: string; assigned_to?: string | null; priority?: string; confirm?: string; resolution?: string; evidence?: { type: 'RUN' | 'DUEL' | 'NOTE' | 'MESSAGE'; id: string }[]; reason: string }) {
    if (input.status && !(REPORT_STATUSES as readonly string[]).includes(input.status)) throw new ApiError(400, 'INVALID_STATUS', 'Unknown report status.');
    return this.db.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "PlayerReport" WHERE id=${id}::uuid FOR UPDATE`;
      const before = await tx.playerReport.findUnique({ where: { id } });
      if (!before) throw new ApiError(404, 'REPORT_NOT_FOUND', 'Report not found.');
      const closing = input.status === 'ACTIONED' || input.status === 'DISMISSED';
      const resolved = ['ACTIONED','DISMISSED'].includes(before.reviewStatus);
      const changedState = Boolean(input.status && input.status!==before.reviewStatus);
      if (input.reason.trim().length<3 || (closing && !input.resolution?.trim())) {
        throw new ApiError(400,'REPORT_REASON_REQUIRED','A reason and a resolution code are required to close a report.');
      }
      if ((closing || resolved && (changedState || input.resolution!==undefined)) && input.confirm !== id) {
        throw new ApiError(409,'CONFIRMATION_REQUIRED','Confirm the report ID before closing or reopening.');
      }
      if (resolved && changedState && input.status!=='IN_REVIEW') throw new ApiError(409,'REPORT_STATE','Reopen a closed report into review first.');
      const existing = (Array.isArray(before.evidence) ? before.evidence : []) as {type:string;id:string}[];
      for (const ref of input.evidence ?? []) {
        if (!await this.reportEvidence(tx,before,ref)) throw new ApiError(404,'REPORT_EVIDENCE_NOT_FOUND','Evidence does not belong to this report.');
      }
      const evidence = [...new Map([...existing,...(input.evidence ?? [])].map(ref=>[ref.type+':'+ref.id,ref])).values()];
      if (evidence.length>50) throw new ApiError(409,'REPORT_EVIDENCE_LIMIT','A report can have at most 50 evidence references.');
      const after = await tx.playerReport.update({
        where: { id },
        data: {
          ...(input.status ? { reviewStatus: input.status } : {}),
          ...(input.assigned_to !== undefined ? { assignedTo: input.assigned_to } : {}),
          ...(input.priority ? {priority:input.priority} : {}),
          ...(input.resolution ? { resolution: input.resolution.trim() } : {}),
          ...(input.evidence ? { evidence } : {}),
          ...(closing ? { resolvedAt: new Date(), resolvedBy: actor.actorId } : {}),
          ...(changedState && !closing ? { resolvedAt: null, resolvedBy: null, resolution:null } : {}),
        },
      });
      await this.audit.record(actor, { action: 'REPORT_UPDATED', targetType: 'REPORT', targetId: id, previous: reportAuditState(before), next: reportAuditState(after), reason: input.reason }, tx);
      return after;
    });
  }

  async inspectEvidence(id: string, type: string, refId: string) {
    const report = await this.db.playerReport.findUnique({where:{id}});
    if (!report) throw new ApiError(404,'REPORT_NOT_FOUND','Report not found.');
    const attached = Array.isArray(report.evidence) && report.evidence.some(value=>{
      const ref = value as {type?: string;id?: string} | null;
      return ref?.type===type && ref.id===refId;
    });
    const evidence = attached ? await this.reportEvidence(this.db,report,{type,id:refId}) : null;
    if (!evidence) throw new ApiError(404,'REPORT_EVIDENCE_NOT_FOUND','Evidence does not belong to this report.');
    return {type,evidence};
  }

  private reportEvidence(db: Prisma.TransactionClient, report: {id:string;targetId:string;reporterId:string},
    ref: {type:string;id:string}) {
    if (!UUID.test(ref.id)) return null;
    const participants = [report.targetId,report.reporterId];
    if (ref.type==='RUN') return db.competitiveRun.findFirst({where:{id:ref.id,playerId:{in:participants}},
      select:{id:true,playerId:true,issuedAt:true,status:true,partition:true,score:{select:{score:true}},riskSignals:true}});
    if (ref.type==='DUEL') return db.duel.findFirst({where:{id:ref.id,creatorId:{in:participants},inviteeId:{in:participants}},
      select:{id:true,state:true,createdAt:true,durationMs:true}});
    if (ref.type==='NOTE') return db.adminNote.findFirst({where:{id:ref.id,targetType:'REPORT',targetId:report.id},
      select:{id:true,body:true,createdAt:true}});
    if (ref.type==='MESSAGE') return db.socialNotification.findFirst({where:{id:ref.id,playerId:report.targetId,
      kind:'SUPPORT_MESSAGE'},select:{id:true,kind:true,createdAt:true,openedAt:true}});
    return null;
  }

  async warn(actor: AdminActor, id: string, body: {confirm:string;reason:string;title_en:string;title_tr:string;body_en:string;body_tr:string}, key:string) {
    if (body.confirm!==id) throw new ApiError(409,'CONFIRMATION_REQUIRED','Confirm the report ID before issuing a warning.');
    if ([body.title_en,body.title_tr,body.body_en,body.body_tr,body.reason].some(value=>value.trim().length<3)) {
      throw new ApiError(400,'REPORT_REASON_REQUIRED','Bilingual warning text and a reason are required.');
    }
    return this.db.$transaction(async tx=>{
      const report = await tx.playerReport.findUnique({where:{id},select:{targetId:true}});
      if (!report) throw new ApiError(404,'REPORT_NOT_FOUND','Report not found.');
      await tx.$queryRaw`SELECT id FROM "Player" WHERE id=${report.targetId}::uuid FOR UPDATE`;
      const player = await tx.player.findFirst({where:{id:report.targetId,deletingAt:null},select:{id:true}});
      if (!player) throw new ApiError(404,'PLAYER_NOT_FOUND','Player not found.');
      const {title_en,title_tr,body_en,body_tr} = body;
      const dedupe = 'warning:'+createHash('sha256').update(actor.keyId+':'+key).digest('hex');
      await raiseNotification(tx,player.id,'SUPPORT_MESSAGE',dedupe,{title_en,title_tr,body_en,body_tr});
      const receipt = {inbox_recorded:true,push_status:'QUEUED_FOR_POLICY_CHECKS'};
      await this.audit.record(actor,{action:'REPORT_WARNING_ISSUED',targetType:'REPORT',targetId:id,next:receipt,reason:body.reason},tx);
      return receipt;
    });
  }

  async appeals(status = 'PENDING') {
    return { items: await this.db.playerSuspension.findMany({ where: { appealStatus: status }, orderBy: { createdAt: 'desc' }, take: 100 }) };
  }

  /** Appeals arrive through support channels; the moderator records them here. */
  async recordAppeal(actor: AdminActor, suspensionId: string, note: string, reason:string) {
    if (reason.trim().length<3) throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
    return this.db.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "PlayerSuspension" WHERE id=${suspensionId}::uuid FOR UPDATE`;
      const before = await tx.playerSuspension.findUnique({ where: { id: suspensionId } });
      if (!before) throw new ApiError(404, 'SUSPENSION_NOT_FOUND', 'Suspension not found.');
      if (before.appealStatus === 'PENDING') throw new ApiError(409, 'APPEAL_PENDING', 'An appeal is already pending.');
      const after = await tx.playerSuspension.update({ where: { id: suspensionId }, data: { appealStatus: 'PENDING', appealNote: note } });
      await this.audit.record(actor, { action: 'APPEAL_RECORDED', targetType: 'PLAYER', targetId: before.playerId, previous: {appeal_status:before.appealStatus}, next:{appeal_status:after.appealStatus}, reason }, tx);
      return after;
    });
  }

  async decideAppeal(actor: AdminActor, suspensionId: string, input: { decision: 'UPHELD' | 'OVERTURNED'; reason: string; confirm: string }) {
    if (input.confirm!==suspensionId) throw new ApiError(409,'CONFIRMATION_REQUIRED','Confirm the suspension ID before deciding the appeal.');
    if (input.reason.trim().length<3) throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
    return this.db.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "PlayerSuspension" WHERE id=${suspensionId}::uuid FOR UPDATE`;
      const before = await tx.playerSuspension.findUnique({ where: { id: suspensionId } });
      if (!before) throw new ApiError(404, 'SUSPENSION_NOT_FOUND', 'Suspension not found.');
      if (before.appealStatus !== 'PENDING') throw new ApiError(409, 'NO_PENDING_APPEAL', 'There is no pending appeal.');
      const now = new Date();
      const after = await tx.playerSuspension.update({
        where: { id: suspensionId },
        data: {
          appealStatus: input.decision, appealReviewedBy: actor.actorId, appealReviewedAt: now,
          ...(input.decision === 'OVERTURNED' && !before.liftedAt ? { liftedAt: now, liftedBy: actor.actorId, liftReason: `appeal: ${input.reason}`.slice(0, 500) } : {}),
        },
      });
      await this.audit.record(actor, { action: `APPEAL_${input.decision}`, targetType: 'PLAYER', targetId: before.playerId, previous: before, next: after, reason: input.reason }, tx);
      return after;
    });
  }
}

function compareVersions(a: string, b: string): number {
  const left = a.split('.').map((part) => Number.parseInt(part, 10) || 0);
  const right = b.split('.').map((part) => Number.parseInt(part, 10) || 0);
  for (let i = 0; i < 3; i += 1) if ((left[i] ?? 0) !== (right[i] ?? 0)) return (left[i] ?? 0) - (right[i] ?? 0);
  return 0;
}

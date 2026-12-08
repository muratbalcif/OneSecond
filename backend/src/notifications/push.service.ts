import { Injectable, Logger, OnModuleDestroy, OnModuleInit, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { ApiError } from '../common/http';
import type { Feature } from '../common/features';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { LiveConfigService } from '../admin/live-config.service';
import {
  CATALOG, catalogType, deepLink, leagueName, localizedParams, normalizeLocale, render, type Category, type NotificationType,
} from './catalog';
import { FirebaseMessagingProvider, isDeadToken, isRetryable, type PushProvider } from './fcm';
import { applyPrefsPatch, backoffMs, decide, normalizePrefs, validTimezone, type NotificationPrefs } from './policy';

/** Pre-OS-40 preference shape, still returned for old clients. */
export const DEFAULT_PUSH_PREFS = {
  social: true, duels: true, daily: true, seasons: true,
  quiet_hours_start: null as number | null, quiet_hours_end: null as number | null,
  daily_reminder_hour: 9, timezone: 'UTC',
};

export const CATEGORY_FLAGS: Record<Category, Feature | null> = {
  social: 'FEATURE_NOTIFICATION_SOCIAL',
  duels: 'FEATURE_NOTIFICATION_DUELS',
  challenges: 'FEATURE_NOTIFICATION_CHALLENGES',
  rewards: 'FEATURE_NOTIFICATION_REWARDS',
  seasons: 'FEATURE_NOTIFICATION_SEASONS',
  achievements: null,
  reminders: 'FEATURE_NOTIFICATION_RETENTION',
  announcements: 'FEATURE_NOTIFICATION_CAMPAIGNS',
};

const PERMISSIONS = ['granted', 'denied', 'not_determined', 'provisional', 'unknown'];
const LEASE_MS = 120_000;

export interface DeviceInput {
  installation_id?: string;
  device_id?: string;
  platform?: string;
  push_token?: string | null;
  app_version?: string;
  build_number?: string;
  locale?: string;
  timezone?: string;
  permission?: string;
  enabled?: boolean;
}

interface OutboxRow {
  id: string;
  playerId: string;
  kind: string;
  dedupeKey: string;
  payload: Prisma.JsonValue;
  attempts: number;
  expiresAt: Date | null;
  campaignId: string | null;
  createdAt: Date;
}

/** Extra eligibility checks run right before dispatch (wired by EngagementService). */
export type EligibilityCheck = (row: { playerId: string; kind: string; payload: Record<string, unknown>; createdAt: Date }) => Promise<boolean>;

@Injectable()
export class PushService implements OnModuleInit, OnModuleDestroy {
  private readonly log = new Logger(PushService.name);
  private timer?: ReturnType<typeof setInterval>;
  private running?: Promise<unknown>;
  readonly workerId = `w-${randomUUID().slice(0, 8)}`;
  provider: PushProvider = new FirebaseMessagingProvider();
  eligibility?: EligibilityCheck;
  /** Hooks run on each worker tick before draining (scheduler, retention, campaigns). */
  readonly tickHooks: Array<(now: Date) => Promise<unknown>> = [];

  constructor(private readonly db: PrismaService, private readonly config: Config, @Optional() private readonly live?: LiveConfigService) {}

  /** Published OS-43E.1 notification policy (empty before the first publish). */
  private policy(): Record<string, unknown> {
    return this.live?.current('notifications').payload ?? {};
  }

  onModuleInit(): void {
    if (!this.config.notificationWorkerEnabled) return;
    this.timer = setInterval(() => {
      if (this.running) return;
      this.running = this.tick()
        .catch((error) => this.log.warn(`Notification worker tick failed: ${errorName(error)}`))
        .finally(() => { this.running = undefined; });
    }, this.config.notificationWorkerIntervalSeconds * 1000);
    this.timer.unref();
  }

  async onModuleDestroy(): Promise<void> {
    if (this.timer) clearInterval(this.timer);
    await this.running;
  }

  async tick(now = new Date()) {
    const hookErrors: string[] = [];
    for (const hook of this.tickHooks) {
      await hook(now).catch((error) => {
        hookErrors.push(errorName(error));
        this.log.warn(`Notification hook failed: ${errorName(error)}`);
      });
    }
    let result = { processed: 0, sent: 0, failed: 0 };
    let error: string | null = null;
    try {
      result = await this.drain(now);
      return result;
    } catch (caught) {
      error = errorName(caught);
      throw caught;
    } finally {
      // Execution history: idle ticks are not recorded, so the table only grows with real work or errors.
      if (result.processed > 0 || hookErrors.length || error) {
        await this.db.notificationWorkerRun.create({ data: {
          workerId: this.workerId, startedAt: now, finishedAt: new Date(), processed: result.processed, sent: result.sent,
          failed: result.failed, hookErrors: hookErrors.slice(0, 10), error: error?.slice(0, 160) ?? null,
        } }).catch((cause) => this.log.warn(`Worker history write failed: ${errorName(cause)}`));
        await this.db.notificationWorkerRun.deleteMany({ where: { startedAt: { lt: new Date(now.getTime() - 30 * 86_400_000) } } })
          .catch(() => undefined);
      }
    }
  }

  // ---------------------------------------------------------------- devices

  async registerDevice(playerId: string, input: DeviceInput) {
    const installationId = (input.installation_id ?? input.device_id ?? '').trim();
    if (!installationId || installationId.length > 128) {
      throw new ApiError(400, 'INVALID_DEVICE', 'Device id is invalid.');
    }
    const platform = ['android', 'ios'].includes(input.platform ?? '') ? input.platform! : 'unknown';
    const pushToken = typeof input.push_token === 'string' ? input.push_token.trim() || null : null;
    if (pushToken && (pushToken.length > 512 || /\s/.test(pushToken))) {
      throw new ApiError(400, 'INVALID_PUSH_TOKEN', 'Push token is invalid.');
    }
    const permission = PERMISSIONS.includes(input.permission ?? '') ? input.permission! : 'unknown';
    const enabled = input.enabled !== false && permission !== 'denied';
    const timezone = validTimezone(input.timezone) ? input.timezone : null;
    const locale = typeof input.locale === 'string' ? input.locale.slice(0, 16) : null;
    const now = new Date();
    await this.db.$transaction(async (tx) => {
      // Account switch / reinstall: this installation and this token belong to exactly one player. Older players'
      // rows lose the token, so their queued messages can never reach this device.
      await tx.playerDevice.updateMany({
        where: { deviceId: installationId, NOT: { playerId } },
        data: { pushToken: null, pushEnabled: false },
      });
      if (pushToken) {
        await tx.playerDevice.updateMany({
          where: { pushToken, NOT: { playerId, deviceId: installationId } },
          data: { pushToken: null, pushEnabled: false },
        });
      }
      const existing = await tx.playerDevice.findUnique({
        where: { playerId_deviceId: { playerId, deviceId: installationId } },
        select: { pushToken: true },
      });
      // A heartbeat without a token keeps the stored token (unless the OS permission is gone).
      const token = pushToken ?? (permission === 'denied' ? null : existing?.pushToken ?? null);
      const data = {
        platform,
        pushToken: token,
        pushEnabled: Boolean(token) && enabled,
        appVersion: input.app_version?.slice(0, 32),
        buildNumber: input.build_number?.slice(0, 16),
        locale,
        timezone,
        permission,
        lastSeenAt: now,
        ...(pushToken && pushToken !== existing?.pushToken ? { tokenUpdatedAt: now } : {}),
      };
      await tx.playerDevice.upsert({
        where: { playerId_deviceId: { playerId, deviceId: installationId } },
        create: { playerId, deviceId: installationId, ...data, tokenUpdatedAt: pushToken ? now : null },
        update: data,
      });
      if (timezone || locale) {
        await tx.playerEngagementState.upsert({
          where: { playerId },
          create: { playerId, timezone: timezone ?? 'UTC', locale: normalizeLocale(locale) },
          update: { ...(timezone ? { timezone } : {}), ...(locale ? { locale: normalizeLocale(locale) } : {}) },
        });
      }
    });
    return { registered: true, installation_id: installationId, push_enabled: Boolean(pushToken) && enabled };
  }

  async updateDevice(playerId: string, installationId: string, input: DeviceInput) {
    const found = await this.db.playerDevice.findUnique({
      where: { playerId_deviceId: { playerId, deviceId: installationId } },
      select: { platform: true },
    });
    if (!found) throw new ApiError(404, 'DEVICE_NOT_FOUND', 'Device is not registered.');
    return this.registerDevice(playerId, { platform: found.platform, ...input, installation_id: installationId });
  }

  /** Logout: the device stops receiving this player's messages immediately. */
  async unregisterDevice(playerId: string, deviceId: string) {
    await this.db.playerDevice.updateMany({
      where: { playerId, deviceId },
      data: { pushToken: null, pushEnabled: false },
    });
    return { unregistered: true };
  }

  // ------------------------------------------------------------ preferences

  async notificationPrefs(playerId: string): Promise<NotificationPrefs> {
    const settings = await this.db.playerSettings.findUnique({ where: { playerId } });
    const values = (settings?.values ?? {}) as Record<string, unknown>;
    return normalizePrefs(values.push);
  }

  /** Legacy GET/PUT shape (pre-OS-40 clients) plus the full OS-40 shape under `notification_preferences`. */
  async preferences(playerId: string) {
    const prefs = await this.notificationPrefs(playerId);
    return {
      preferences: {
        ...DEFAULT_PUSH_PREFS,
        social: prefs.social, duels: prefs.duels, daily: prefs.challenges, seasons: prefs.seasons,
        quiet_hours_start: prefs.quiet_hours_enabled ? Number(prefs.quiet_hours_start.slice(0, 2)) : null,
        quiet_hours_end: prefs.quiet_hours_enabled ? Number(prefs.quiet_hours_end.slice(0, 2)) : null,
        timezone: prefs.timezone,
      },
      notification_preferences: prefs,
    };
  }

  async updatePreferences(playerId: string, raw: Record<string, unknown>) {
    const patch: Record<string, unknown> = {};
    for (const key of ['social', 'duels', 'seasons', 'daily', 'timezone'] as const) {
      if (raw[key] !== undefined) patch[key] = raw[key];
    }
    if (raw.quiet_hours_start != null && raw.quiet_hours_end != null) {
      patch.quiet_hours_enabled = true;
      patch.quiet_hours_start = `${String(raw.quiet_hours_start).padStart(2, '0')}:00`;
      patch.quiet_hours_end = `${String(raw.quiet_hours_end).padStart(2, '0')}:00`;
    }
    await this.patchPreferences(playerId, patch);
    return this.preferences(playerId);
  }

  async patchPreferences(playerId: string, patch: Record<string, unknown>) {
    return this.db.$transaction(async (tx) => {
      const existing = await tx.playerSettings.findUnique({ where: { playerId } });
      const previous = (existing?.values && typeof existing.values === 'object' && !Array.isArray(existing.values))
        ? (existing.values as Record<string, unknown>) : {};
      const next = applyPrefsPatch(normalizePrefs(previous.push), patch);
      if (typeof next === 'string') throw new ApiError(400, next, 'Notification preference is invalid.');
      await tx.playerSettings.upsert({
        where: { playerId },
        create: { playerId, values: { push: next } as unknown as Prisma.InputJsonValue },
        update: { values: { ...previous, push: next } as unknown as Prisma.InputJsonValue },
      });
      await tx.playerEngagementState.upsert({
        where: { playerId },
        create: { playerId, timezone: next.timezone, locale: normalizeLocale(next.locale) },
        update: { timezone: next.timezone, locale: normalizeLocale(next.locale) },
      });
      return { preferences: next };
    });
  }

  /** Kept for callers that enqueue after creating their own inbox row. */
  async enqueueFromNotification(playerId: string, kind: string, dedupeKey: string, payload: Record<string, unknown>) {
    const { enqueuePushOutbox } = await import('./outbox');
    await enqueuePushOutbox(this.db as unknown as Prisma.TransactionClient, playerId, kind, dedupeKey, payload as Prisma.InputJsonValue);
  }

  // ----------------------------------------------------------------- worker

  private categoryEnabled(category: Category): boolean {
    const flag = CATEGORY_FLAGS[category];
    return this.config.enabled('FEATURE_PUSH_NOTIFICATIONS') && (flag === null || this.config.enabled(flag));
  }

  /**
   * One worker pass. Multi-worker safe: rows are leased with FOR UPDATE SKIP LOCKED; a crashed worker's lease
   * expires and the row is retried. Delivery is at-least-once (a crash after FCM accepted but before SENT is
   * recorded can resend; collapse keys make the duplicate replace the first on the device).
   */
  async drain(now = new Date()): Promise<{ processed: number; sent: number; failed: number }> {
    // Columns are TIMESTAMP(3) holding UTC; compare against UTC wall time explicitly so the database session
    // timezone (often local on dev machines) cannot shift leases, expiry or availability.
    const at = utc(now);
    const lease = utc(new Date(now.getTime() + LEASE_MS));
    await this.db.$executeRaw`UPDATE "PushOutbox" SET "status" = 'PENDING', "lockedBy" = NULL, "lockedUntil" = NULL, "sentAt" = NULL
      WHERE "status" = 'SENDING' AND "lockedUntil" < ${at}`;
    await this.db.$executeRaw`UPDATE "PushOutbox" SET "status" = 'EXPIRED', "updatedAt" = ${at}
      WHERE "status" IN ('PENDING', 'BLOCKED') AND "expiresAt" IS NOT NULL AND "expiresAt" < ${at}`;
    if (!this.config.enabled('FEATURE_PUSH_NOTIFICATIONS')) return { processed: 0, sent: 0, failed: 0 };
    const rows = await this.db.$queryRaw<OutboxRow[]>`
      UPDATE "PushOutbox" SET "status" = 'SENDING', "lockedBy" = ${this.workerId},
        "lockedUntil" = ${lease}, "updatedAt" = ${at}
      WHERE "id" IN (
        SELECT "id" FROM "PushOutbox" WHERE "status" = 'PENDING' AND "availableAt" <= ${at}
        ORDER BY "availableAt" LIMIT ${this.config.notificationBatchSize} FOR UPDATE SKIP LOCKED)
      RETURNING "id", "playerId", "kind", "dedupeKey", "payload", "attempts", "expiresAt", "campaignId", "createdAt"`;
    let sent = 0;
    let failed = 0;
    for (const row of rows) {
      try {
        const outcome = await this.dispatch(row, now);
        if (outcome === 'SENT') sent += 1;
        if (outcome === 'FAILED') failed += 1;
      } catch (error) {
        failed += 1;
        await this.retry(row, now, errorName(error));
      }
    }
    return { processed: rows.length, sent, failed };
  }

  private async finish(row: OutboxRow, status: string, reason: string | null, now: Date,
    extra: Prisma.PushOutboxUpdateManyMutationInput = {}, devices = 0) {
    await this.db.pushOutbox.updateMany({
      where: { id: row.id, lockedBy: this.workerId },
      data: { status, lastError: reason, lockedBy: null, lockedUntil: null, updatedAt: now, ...extra },
    });
    await this.db.notificationDeliveryEvent.create({
      data: { outboxId: row.id, playerId: row.playerId, kind: row.kind, event: status, errorCode: reason, devices },
    }).catch(() => undefined);
  }

  private async retry(row: OutboxRow, now: Date, reason: string) {
    const attempts = row.attempts + 1;
    const dead = attempts >= this.config.notificationMaxRetries;
    await this.finish(row, dead ? 'DEAD' : 'PENDING', reason.slice(0, 150), now, {
      attempts, sentAt: null, availableAt: new Date(now.getTime() + backoffMs(attempts)),
    });
  }

  private async dispatch(row: OutboxRow, now: Date): Promise<'SENT' | 'SKIPPED' | 'FAILED' | 'DEFERRED'> {
    const type = catalogType(row.kind);
    if (!type || !CATALOG[type].push) {
      await this.finish(row, 'SKIPPED', 'INBOX_ONLY', now);
      return 'SKIPPED';
    }
    const entry = CATALOG[type];
    const automations = this.policy().automations as Record<string, unknown> | undefined;
    if (automations?.[type] === false) {
      await this.finish(row, 'SKIPPED', 'AUTOMATION_DISABLED', now);
      return 'SKIPPED';
    }
    if (!this.categoryEnabled(entry.category)) {
      await this.finish(row, 'SKIPPED', 'FEATURE_DISABLED', now);
      return 'SKIPPED';
    }
    if (row.expiresAt && row.expiresAt < now) {
      await this.finish(row, 'EXPIRED', null, now);
      return 'SKIPPED';
    }
    const payload = (row.payload && typeof row.payload === 'object' && !Array.isArray(row.payload) ? row.payload : {}) as Record<string, unknown>;
    if (row.campaignId && !row.dedupeKey.startsWith('campaign_test:')) {
      const campaign = await this.db.notificationCampaign.findUnique({ where: { id: row.campaignId }, select: { status: true } });
      if (campaign?.status === 'PAUSED') {
        await this.finish(row, 'PENDING', 'CAMPAIGN_PAUSED', now, { availableAt: new Date(now.getTime() + 600_000) });
        return 'DEFERRED';
      }
      if (!campaign || !['ACTIVE', 'COMPLETED'].includes(campaign.status)) {
        await this.finish(row, 'CANCELLED', 'CAMPAIGN_INACTIVE', now);
        return 'SKIPPED';
      }
    }
    if (this.eligibility && !(await this.eligibility({ playerId: row.playerId, kind: type, payload, createdAt: row.createdAt }))) {
      await this.finish(row, 'SKIPPED', 'NOT_ELIGIBLE', now);
      return 'SKIPPED';
    }

    // Reserve the engagement budget under the player's row lock so concurrent workers cannot both spend it.
    const verdict = await this.db.$transaction(async (tx) => {
      await tx.playerEngagementState.upsert({ where: { playerId: row.playerId }, create: { playerId: row.playerId }, update: {} });
      await tx.$queryRaw`SELECT "playerId" FROM "PlayerEngagementState" WHERE "playerId" = ${row.playerId}::uuid FOR UPDATE`;
      const settings = await tx.playerSettings.findUnique({ where: { playerId: row.playerId } });
      const prefs = normalizePrefs(((settings?.values ?? {}) as Record<string, unknown>).push);
      const state = await tx.playerEngagementState.findUniqueOrThrow({ where: { playerId: row.playerId } });
      if (!validTimezone(prefs.timezone) || prefs.timezone === 'UTC') prefs.timezone = state.timezone;
      const sentEngagement = entry.engagement ? (await tx.pushOutbox.findMany({
        where: { playerId: row.playerId, engagement: true, sentAt: { gte: new Date(now.getTime() - 7 * 86_400_000) }, NOT: { id: row.id } },
        select: { sentAt: true },
      })).map((r) => r.sentAt!) : [];
      const decision = decide({
        now, prefs, category: entry.category, engagement: entry.engagement, sentEngagement,
        limits: {
          // A published policy can only tighten the deployment caps.
          maxDaily: tighter(this.config.notificationMaxDailyReminders, this.policy().max_daily_reminders, Math.min),
          maxWeekly: tighter(this.config.notificationMaxWeeklyEngagement, this.policy().max_weekly_engagement, Math.min),
          minIntervalHours: tighter(this.config.notificationMinReminderIntervalHours, this.policy().min_interval_hours, Math.max),
          quietStart: this.config.notificationQuietHoursStart,
          quietEnd: this.config.notificationQuietHoursEnd,
        },
      });
      if (decision.action === 'SEND') {
        await tx.pushOutbox.update({ where: { id: row.id }, data: { sentAt: now, engagement: entry.engagement, category: entry.category } });
      }
      return { decision, locale: normalizeLocale(prefs.locale !== 'en' ? prefs.locale : state.locale) };
    });

    if (verdict.decision.action === 'SKIP') {
      await this.finish(row, 'SKIPPED', verdict.decision.reason, now);
      return 'SKIPPED';
    }
    if (verdict.decision.action === 'DEFER') {
      const until = verdict.decision.until;
      if (row.expiresAt && until >= row.expiresAt) {
        await this.finish(row, 'EXPIRED', verdict.decision.reason, now);
        return 'SKIPPED';
      }
      await this.finish(row, 'PENDING', verdict.decision.reason, now, { availableAt: until });
      return 'DEFERRED';
    }

    const devices = await this.db.playerDevice.findMany({
      where: { playerId: row.playerId, pushEnabled: true, pushToken: { not: null }, NOT: { permission: 'denied' } },
      select: { deviceId: true, pushToken: true },
    });
    if (!devices.length) {
      await this.finish(row, 'SKIPPED', 'NO_DEVICE', now, { sentAt: null });
      return 'SKIPPED';
    }
    const inbox = await this.db.socialNotification.findUnique({
      where: { playerId_kind_dedupeKey: { playerId: row.playerId, kind: row.kind, dedupeKey: row.dedupeKey } },
      select: { id: true },
    });
    const params: Record<string, unknown> = { ...payload };
    if (type === 'RANK_PROMOTION' && typeof payload.league_id === 'string') params.league = leagueName(payload.league_id, verdict.locale);
    Object.assign(params, localizedParams(type, verdict.locale, payload));
    const override = (this.live?.current('templates').payload.overrides as Record<string, Record<string, string>> | undefined)?.[type]?.[verdict.locale];
    const text = render(type, verdict.locale, params, override);
    const unread = await this.db.socialNotification.count({ where: { playerId: row.playerId, readAt: null, deletedAt: null } });
    const tokens = devices.map((d) => d.pushToken!);
    const result = await this.provider.send({
      tokens,
      title: text.title,
      body: text.body,
      category: entry.category,
      data: { ...deepLink(type, inbox?.id ?? null, payload), category: entry.category },
      ttlSeconds: Math.max(60, Math.floor(((row.expiresAt?.getTime() ?? now.getTime() + entry.ttlSeconds * 1000) - now.getTime()) / 1000)),
      collapseKey: `${type}:${row.dedupeKey}`.slice(0, 100),
      badge: unread,
    });
    if (!result.configured) {
      await this.finish(row, 'BLOCKED', 'FCM_CREDENTIALS_MISSING', now, { attempts: row.attempts + 1, sentAt: null });
      return 'FAILED';
    }
    const dead = tokens.filter((_t, i) => isDeadToken(result.errors[i] ?? null));
    if (dead.length) {
      await this.db.playerDevice.updateMany({ where: { pushToken: { in: dead } }, data: { pushToken: null, pushEnabled: false } });
    }
    if (result.successCount > 0) {
      await this.finish(row, 'SENT', null, now, { attempts: row.attempts + 1 }, result.successCount);
      return 'SENT';
    }
    const retryable = result.errors.find((e) => isRetryable(e));
    if (retryable) {
      await this.retry(row, now, retryable);
      return 'FAILED';
    }
    await this.finish(row, 'SKIPPED', 'NO_VALID_TOKEN', now, { attempts: row.attempts + 1, sentAt: null });
    return 'SKIPPED';
  }
}

/** A UTC instant as a timezone-less timestamp literal for raw SQL against TIMESTAMP(3) columns. */
export function utc(at: Date): Prisma.Sql {
  return Prisma.sql`(${at.toISOString()}::timestamptz AT TIME ZONE 'UTC')`;
}

/** Error text for logs without message bodies (which may echo request data). */
function errorName(error: unknown): string {
  return error instanceof Error ? `${error.name}:${(error as { code?: string }).code ?? ''}` : 'unknown';
}

export type { NotificationType };

function tighter(base: number, live: unknown, pick: (a: number, b: number) => number) {
  return typeof live === 'number' && Number.isFinite(live) ? pick(base, live) : base;
}

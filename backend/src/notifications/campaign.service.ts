import { Injectable, OnModuleInit } from '@nestjs/common';
import { Prisma, type NotificationCampaign } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { DESTINATIONS, render } from './catalog';
import { enqueuePushOutbox } from './outbox';
import { normalizePrefs } from './policy';
import { PushService } from './push.service';

/** Validated audience rules (JSON, never SQL). Every field is optional; empty = all opted-in players. */
export interface AudienceRules {
  platforms?: Array<'android' | 'ios'>;
  locales?: Array<'en' | 'tr'>;
  inactive_days_min?: number;
  active_within_days?: number;
  min_app_version?: string;
}

export interface CampaignInput {
  name: string;
  title_en: string;
  body_en: string;
  title_tr: string;
  body_tr: string;
  destination?: string;
  audience?: AudienceRules;
  scheduled_at?: string;
}

const TRANSITIONS: Record<string, string[]> = {
  DRAFT: ['SCHEDULED', 'CANCELLED'],
  SCHEDULED: ['ACTIVE', 'PAUSED', 'CANCELLED', 'EXPIRED'],
  ACTIVE: ['PAUSED', 'CANCELLED', 'COMPLETED', 'EXPIRED'],
  PAUSED: ['ACTIVE', 'CANCELLED', 'EXPIRED'],
  /** Fully enqueued: cancelling or expiring still stops rows that have not been sent yet. */
  COMPLETED: ['CANCELLED', 'EXPIRED'],
};
const BATCH = 500;

export function validateAudience(raw: unknown): AudienceRules {
  if (raw === undefined || raw === null) return {};
  if (typeof raw !== 'object' || Array.isArray(raw)) throw new ApiError(400, 'INVALID_AUDIENCE', 'Audience must be an object.');
  const value = raw as Record<string, unknown>;
  const allowed = ['platforms', 'locales', 'inactive_days_min', 'active_within_days', 'min_app_version'];
  for (const key of Object.keys(value)) {
    if (!allowed.includes(key)) throw new ApiError(400, 'INVALID_AUDIENCE', `Unknown audience rule: ${key.slice(0, 32)}`);
  }
  const out: AudienceRules = {};
  if (value.platforms !== undefined) {
    if (!Array.isArray(value.platforms) || !value.platforms.every((p) => p === 'android' || p === 'ios')) {
      throw new ApiError(400, 'INVALID_AUDIENCE', 'platforms must list android/ios.');
    }
    out.platforms = value.platforms as AudienceRules['platforms'];
  }
  if (value.locales !== undefined) {
    if (!Array.isArray(value.locales) || !value.locales.every((p) => p === 'en' || p === 'tr')) {
      throw new ApiError(400, 'INVALID_AUDIENCE', 'locales must list en/tr.');
    }
    out.locales = value.locales as AudienceRules['locales'];
  }
  for (const key of ['inactive_days_min', 'active_within_days'] as const) {
    if (value[key] !== undefined) {
      const n = value[key];
      if (typeof n !== 'number' || !Number.isInteger(n) || n < 0 || n > 365) throw new ApiError(400, 'INVALID_AUDIENCE', `${key} must be 0-365.`);
      out[key] = n;
    }
  }
  if (value.min_app_version !== undefined) {
    if (typeof value.min_app_version !== 'string' || !/^\d+(\.\d+){0,3}$/.test(value.min_app_version)) {
      throw new ApiError(400, 'INVALID_AUDIENCE', 'min_app_version must look like 1.2.3.');
    }
    out.min_app_version = value.min_app_version;
  }
  return out;
}

export function versionAtLeast(version: string | null | undefined, minimum: string): boolean {
  if (!version) return false;
  const a = version.split(/[.-]/).map((v) => Number(v) || 0);
  const b = minimum.split('.').map(Number);
  for (let i = 0; i < Math.max(a.length, b.length); i += 1) {
    if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) > (b[i] ?? 0);
  }
  return true;
}

/**
 * Announcement campaigns: draft → schedule → activate (explicit confirmation by name) → batched enqueue by the
 * worker. Only players who opted in to announcements and have a push-enabled device are targeted.
 */
@Injectable()
export class CampaignService implements OnModuleInit {
  constructor(private readonly db: PrismaService, private readonly config: Config, private readonly push: PushService) {}

  onModuleInit(): void {
    this.push.tickHooks.push((now) => this.advance(now));
  }

  private validate(input: CampaignInput) {
    const text = (value: unknown, max: number, field: string) => {
      if (typeof value !== 'string' || !value.trim() || value.length > max) throw new ApiError(400, 'INVALID_CAMPAIGN', `${field} is required (max ${max}).`);
      return value.trim();
    };
    const destination = input.destination ?? 'HOME';
    if (!(DESTINATIONS as readonly string[]).includes(destination)) throw new ApiError(400, 'INVALID_CAMPAIGN', 'Destination is not allowed.');
    const scheduledAt = input.scheduled_at ? new Date(input.scheduled_at) : null;
    if (scheduledAt && Number.isNaN(scheduledAt.getTime())) throw new ApiError(400, 'INVALID_CAMPAIGN', 'scheduled_at is invalid.');
    return {
      name: text(input.name, 80, 'name'),
      titleEn: text(input.title_en, 80, 'title_en'), bodyEn: text(input.body_en, 240, 'body_en'),
      titleTr: text(input.title_tr, 80, 'title_tr'), bodyTr: text(input.body_tr, 240, 'body_tr'),
      destination, audience: validateAudience(input.audience) as Prisma.InputJsonValue, scheduledAt,
    };
  }

  async create(input: CampaignInput, adminId: string) {
    return this.db.notificationCampaign.create({ data: { ...this.validate(input), createdBy: adminId.slice(0, 64) } });
  }

  async list() {
    return this.db.notificationCampaign.findMany({ orderBy: { createdAt: 'desc' }, take: 100 });
  }

  async get(id: string) {
    const row = await this.db.notificationCampaign.findUnique({ where: { id } });
    if (!row) throw new ApiError(404, 'CAMPAIGN_NOT_FOUND', 'Campaign not found.');
    return row;
  }

  /** Rendered texts + audience size (no player identifiers). */
  async preview(id: string) {
    const campaign = await this.get(id);
    let audience = 0;
    let cursor: string | null = null;
    for (;;) {
      const batch = await this.audienceBatch(campaign.audience, cursor);
      audience += batch.ids.length;
      if (!batch.next) break;
      cursor = batch.next;
    }
    return {
      id, audience,
      en: render('CAMPAIGN_ANNOUNCEMENT', 'en', { title: campaign.titleEn, body: campaign.bodyEn }),
      tr: render('CAMPAIGN_ANNOUNCEMENT', 'tr', { title: campaign.titleTr, body: campaign.bodyTr }),
    };
  }

  /** Test send to the calling admin's own devices only. */
  async test(id: string, adminPlayerId: string) {
    const campaign = await this.get(id);
    await this.enqueueFor(campaign, [adminPlayerId], `campaign_test:${id}:${Date.now()}`);
    return { queued: true };
  }

  async transition(id: string, to: string, confirm?: string,
    onTransition?: (tx: Prisma.TransactionClient, before: NotificationCampaign, after: NotificationCampaign) => Promise<void>) {
    return this.db.$transaction(async (tx) => {
      const campaign = await this.lockCampaign(tx, id);
      if (!campaign) throw new ApiError(404, 'CAMPAIGN_NOT_FOUND', 'Campaign not found.');
      if (!TRANSITIONS[campaign.status]?.includes(to)) {
        throw new ApiError(409, 'CAMPAIGN_STATE', `Cannot move a ${campaign.status} campaign to ${to}.`);
      }
      if (to === 'ACTIVE' && confirm !== campaign.name) {
        throw new ApiError(400, 'CONFIRMATION_REQUIRED', 'Activation requires confirm = the exact campaign name.');
      }
      if (to === 'ACTIVE' && !this.config.enabled('FEATURE_NOTIFICATION_CAMPAIGNS')) {
        throw new ApiError(409, 'FEATURE_DISABLED', 'FEATURE_NOTIFICATION_CAMPAIGNS is off.');
      }
      const data: Prisma.NotificationCampaignUpdateInput = { status: to };
      if (to === 'ACTIVE' && !campaign.activatedAt) data.activatedAt = new Date();
      if (to === 'SCHEDULED' && !campaign.scheduledAt) data.scheduledAt = new Date();
      const updated = await tx.notificationCampaign.update({ where: { id }, data });
      await onTransition?.(tx, campaign, updated);
      if (to === 'CANCELLED' || to === 'EXPIRED') {
        // EXPIRED = the message is no longer relevant (terminal, like cancel, but kept distinct for reporting).
        await tx.pushOutbox.updateMany({ where: { campaignId: id, status: 'PENDING' },
          data: { status: to, lastError: `CAMPAIGN_${to}` } });
      }
      return updated;
    });
  }

  /** Worker hook: an audience batch and cursor move commit together under the same lock as pause or cancel. */
  async advance(now = new Date()) {
    if (!this.config.enabled('FEATURE_NOTIFICATION_CAMPAIGNS') || !this.config.enabled('FEATURE_PUSH_NOTIFICATIONS')) return 0;
    const campaigns = await this.db.notificationCampaign.findMany({
      where: { status: 'ACTIVE', OR: [{ scheduledAt: null }, { scheduledAt: { lte: now } }] }, take: 5, select: { id: true },
    });
    let queued = 0;
    for (const { id } of campaigns) {
      queued += await this.db.$transaction(async (tx) => {
        const campaign = await this.lockCampaign(tx, id);
        if (campaign?.status !== 'ACTIVE' || (campaign.scheduledAt && campaign.scheduledAt > now)) return 0;
        const batch = await this.audienceBatch(campaign.audience, campaign.cursor, tx);
        await this.enqueueFor(campaign, batch.ids, `campaign:${id}`, tx);
        await tx.notificationCampaign.update({
          where: { id },
          data: { cursor: batch.next, enqueued: { increment: batch.ids.length },
            ...(batch.next ? {} : { status: 'COMPLETED', completedAt: now }) },
        });
        return batch.ids.length;
      });
    }
    return queued;
  }

  private async lockCampaign(tx: Prisma.TransactionClient, id: string) {
    const [locked] = await tx.$queryRaw<{ id: string }[]>`SELECT id FROM "NotificationCampaign" WHERE id = ${id}::uuid FOR UPDATE`;
    return locked ? tx.notificationCampaign.findUnique({ where: { id: locked.id } }) : null;
  }

  private async enqueueFor(campaign: NotificationCampaign, ids: string[], dedupe: string, tx?: Prisma.TransactionClient) {
    if (!ids.length) return;
    const enqueue = async (client: Prisma.TransactionClient) => {
      for (const playerId of ids) {
        await enqueuePushOutbox(client, playerId, 'CAMPAIGN_ANNOUNCEMENT', dedupe, {
          campaign_id: campaign.id, title_en: campaign.titleEn, body_en: campaign.bodyEn,
          title_tr: campaign.titleTr, body_tr: campaign.bodyTr, destination: campaign.destination,
        }, { campaignId: campaign.id });
      }
    };
    if (tx) await enqueue(tx);
    else await this.db.$transaction(enqueue);
  }

  /** Players (by id cursor) with a push device who opted in to announcements and match the rules. */
  async audienceBatch(raw: Prisma.JsonValue, cursor: string | null, db: Prisma.TransactionClient = this.db): Promise<{ ids: string[]; next: string | null }> {
    const rules = validateAudience(raw);
    const devices = await db.playerDevice.findMany({
      where: {
        pushEnabled: true, pushToken: { not: null },
        ...(cursor ? { playerId: { gt: cursor } } : {}),
        ...(rules.platforms ? { platform: { in: rules.platforms } } : {}),
      },
      orderBy: { playerId: 'asc' },
      select: { playerId: true, appVersion: true },
      take: BATCH,
    });
    if (!devices.length) return { ids: [], next: null };
    const candidates = [...new Set(devices.filter((d) => !rules.min_app_version || versionAtLeast(d.appVersion, rules.min_app_version)).map((d) => d.playerId))];
    const [settings, states] = await Promise.all([
      db.playerSettings.findMany({ where: { playerId: { in: candidates } } }),
      db.playerEngagementState.findMany({ where: { playerId: { in: candidates } } }),
    ]);
    const prefs = new Map(settings.map((s) => [s.playerId, normalizePrefs((s.values as Record<string, unknown>)?.push)]));
    const stateOf = new Map(states.map((s) => [s.playerId, s]));
    const now = Date.now();
    const ids = candidates.filter((id) => {
      const p = prefs.get(id) ?? normalizePrefs(undefined);
      if (!p.enabled || !p.announcements) return false;
      const state = stateOf.get(id);
      const locale = state?.locale ?? p.locale;
      if (rules.locales && !rules.locales.includes(locale === 'tr' ? 'tr' : 'en')) return false;
      const idle = state ? (now - state.lastActiveAt.getTime()) / 86_400_000 : Infinity;
      if (rules.inactive_days_min !== undefined && idle < rules.inactive_days_min) return false;
      if (rules.active_within_days !== undefined && idle > rules.active_within_days) return false;
      return true;
    });
    return { ids, next: devices.length === BATCH ? devices[devices.length - 1]!.playerId : null };
  }

  /** Aggregate delivery metrics (counts only, no identifiers). */
  async metrics(since: Date) {
    const events = await this.db.notificationDeliveryEvent.groupBy({
      by: ['kind', 'event', 'errorCode'], where: { createdAt: { gte: since } }, _count: { _all: true },
    });
    const [opened, delivered] = await Promise.all([
      this.db.socialNotification.count({ where: { openedAt: { gte: since } } }),
      this.db.pushOutbox.count({ where: { status: 'SENT', sentAt: { gte: since } } }),
    ]);
    const tokens = await this.db.playerDevice.groupBy({ by: ['platform', 'permission'], where: { pushToken: { not: null } }, _count: { _all: true } });
    return {
      since: since.toISOString(),
      // reason is the worker's skip/failure code (e.g. NO_DEVICE, QUIET_HOURS); never a token or player id.
      delivery: events.map((e) => ({ kind: e.kind, event: e.event, reason: e.errorCode, count: e._count._all })),
      sent: delivered, opened,
      devices: tokens.map((t) => ({ platform: t.platform, permission: t.permission, count: t._count._all })),
    };
  }
}

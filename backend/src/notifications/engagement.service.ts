import { Injectable, OnModuleInit } from '@nestjs/common';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { CATALOG, normalizeLocale, type NotificationType } from './catalog';
import { raiseNotification } from './outbox';
import { dueRetentionStage, localParts, validTimezone } from './policy';
import { PushService, utc } from './push.service';

export const ACTIVITY_KINDS = ['foreground', 'game_completed', 'challenge', 'ranked', 'duel'] as const;
const SWEEP_LIMIT = 500;
const ACTIVITY_THROTTLE_MS = 10 * 60_000;

/** Local-time slots (minutes after midnight). weekday: 0 = Sunday … 6 = Saturday; undefined = every day. */
const SLOTS: Array<{ minutes: number; weekday?: number; key: string }> = [
  { minutes: 9 * 60 + 30, key: 'morning' },
  { minutes: 18 * 60, key: 'evening' },
  { minutes: 20 * 60, key: 'streak' },
  { minutes: 18 * 60, weekday: 1, key: 'weekly_new' },
  { minutes: 18 * 60, weekday: 0, key: 'weekly_end' },
];

function utcDate(at: Date): string {
  return at.toISOString().slice(0, 10);
}

/**
 * Activity tracking, the inactivity retention engine, timezone-aware reminder scheduling and dispatch-time
 * eligibility. Everything here only ever describes real state read from PostgreSQL.
 */
@Injectable()
export class EngagementService implements OnModuleInit {
  private lastPrune = 0;

  constructor(private readonly db: PrismaService, private readonly config: Config, private readonly push: PushService) {}

  onModuleInit(): void {
    this.push.eligibility = (row) => this.stillEligible(row);
    this.push.tickHooks.push((now) => this.runScheduled(now));
  }

  async runScheduled(now = new Date()) {
    if (!this.config.enabled('FEATURE_PUSH_NOTIFICATIONS')) return { retention: 0, scheduled: 0, duels: 0 };
    const retention = this.config.enabled('FEATURE_NOTIFICATION_RETENTION') ? await this.retentionSweep(now) : 0;
    const scheduled = await this.scheduleDay(now);
    const duels = this.config.enabled('FEATURE_NOTIFICATION_DUELS') ? await this.duelExpirySweep(now) : 0;
    if (now.getTime() - this.lastPrune > 3_600_000) {
      this.lastPrune = now.getTime();
      await this.prune(now);
    }
    return { retention, scheduled, duels };
  }

  // ---------------------------------------------------------------- activity

  /** Meaningful activity only (foreground session, completed game, challenge/ranked/duel play). */
  async recordActivity(playerId: string, input: { kind?: string; timezone?: string; locale?: string }, now = new Date()) {
    if (!ACTIVITY_KINDS.includes(input.kind as (typeof ACTIVITY_KINDS)[number])) {
      throw new ApiError(400, 'INVALID_ACTIVITY', 'Activity kind is invalid.');
    }
    const timezone = validTimezone(input.timezone) ? input.timezone : undefined;
    const locale = input.locale ? normalizeLocale(input.locale) : undefined;
    const state = await this.db.playerEngagementState.findUnique({ where: { playerId } });
    if (state && state.retentionStage === 0 && now.getTime() - state.lastActiveAt.getTime() < ACTIVITY_THROTTLE_MS
        && (!timezone || timezone === state.timezone) && (!locale || locale === state.locale)) {
      return { recorded: false };
    }
    await this.db.$transaction(async (tx) => {
      await tx.playerEngagementState.upsert({
        where: { playerId },
        create: { playerId, lastActiveAt: now, timezone: timezone ?? 'UTC', locale: locale ?? 'en' },
        update: { lastActiveAt: now, retentionStage: 0, retentionStageAt: null, ...(timezone ? { timezone } : {}), ...(locale ? { locale } : {}) },
      });
      if (state && state.retentionStage > 0) {
        // The player came back: a new inactivity cycle starts and queued comeback reminders are void.
        await tx.pushOutbox.updateMany({
          where: { playerId, status: 'PENDING', kind: { startsWith: 'RETENTION_' } },
          data: { status: 'CANCELLED', lastError: 'PLAYER_RETURNED' },
        });
      }
    });
    return { recorded: true };
  }

  // --------------------------------------------------------------- retention

  async retentionSweep(now = new Date()): Promise<number> {
    const days = this.config.notificationRetentionDays;
    const rows = await this.db.$queryRaw<Array<{ playerId: string; lastActiveAt: Date; retentionStage: number }>>`
      SELECT s."playerId", s."lastActiveAt", s."retentionStage" FROM "PlayerEngagementState" s
      WHERE s."lastActiveAt" < ${utc(new Date(now.getTime() - days[0]! * 86_400_000))} AND s."retentionStage" < ${days.length}
        AND EXISTS (SELECT 1 FROM "PlayerDevice" d WHERE d."playerId" = s."playerId" AND d."pushEnabled" AND d."pushToken" IS NOT NULL)
      ORDER BY s."lastActiveAt" LIMIT ${SWEEP_LIMIT}`;
    let queued = 0;
    for (const row of rows) {
      const stage = dueRetentionStage(now, row.lastActiveAt, row.retentionStage, days);
      if (!stage) continue;
      const type = `RETENTION_DAY_${days[stage - 1]}` as NotificationType;
      const done = await this.db.$transaction(async (tx) => {
        // Guarded update: only one worker advances a player's stage; each stage once per inactivity cycle.
        const claimed = await tx.playerEngagementState.updateMany({
          where: { playerId: row.playerId, retentionStage: { lt: stage }, lastActiveAt: row.lastActiveAt },
          data: { retentionStage: stage, retentionStageAt: now },
        });
        if (!claimed.count) return false;
        if (type in CATALOG) { // stages outside the catalog (custom NOTIFICATION_RETENTION_DAYS) only advance the stage
          await raiseNotification(tx, row.playerId, type, `retention:${row.lastActiveAt.getTime()}:${stage}`, {}, { inbox: false, availableAt: now });
        }
        return true;
      });
      if (done) queued += 1;
    }
    return queued;
  }

  // -------------------------------------------------------------- scheduling

  /** Plans each player's local day once: rows are queued for the slot instants and rechecked at dispatch. */
  async scheduleDay(now = new Date()): Promise<number> {
    const rows = await this.db.$queryRaw<Array<{ playerId: string; timezone: string }>>`
      SELECT s."playerId", s."timezone" FROM "PlayerEngagementState" s
      WHERE (s."lastScheduledDate" IS NULL
          OR s."lastScheduledDate" < to_char(${now.toISOString()}::timestamptz AT TIME ZONE s."timezone", 'YYYY-MM-DD'))
        AND EXISTS (SELECT 1 FROM "PlayerDevice" d WHERE d."playerId" = s."playerId" AND d."pushEnabled" AND d."pushToken" IS NOT NULL)
      LIMIT ${SWEEP_LIMIT}`;
    let queued = 0;
    for (const row of rows) {
      const local = localParts(now, row.timezone);
      for (const slot of SLOTS) {
        if (slot.weekday !== undefined && slot.weekday !== local.weekday) continue;
        // shortcut: slot instant ignores a DST change later the same day (≤1 h off twice a year), fine for reminders.
        const at = new Date(now.getTime() + (slot.minutes - local.minutes) * 60_000);
        if (at.getTime() < now.getTime() - 5 * 60_000) continue;
        const type = await this.slotType(row.playerId, slot.key, at);
        if (!type) continue;
        await this.db.$transaction((tx) => raiseNotification(tx, row.playerId, type, `${slot.key}:${local.date}`, {}, { inbox: false, availableAt: at }));
        queued += 1;
      }
      await this.db.playerEngagementState.updateMany({ where: { playerId: row.playerId }, data: { lastScheduledDate: local.date } });
    }
    return queued;
  }

  private async slotType(playerId: string, slot: string, at: Date): Promise<NotificationType | null> {
    const challenges = this.config.enabled('FEATURE_NOTIFICATION_CHALLENGES') && this.config.enabled('FEATURE_ONLINE_DAILY_CHALLENGES');
    switch (slot) {
      case 'morning': {
        if (this.config.enabled('FEATURE_NOTIFICATION_REWARDS') && this.config.enabled('FEATURE_ADMOB_SSV')
            && await this.dailyRewardOpen(playerId, at, true)) return 'DAILY_REWARD_AVAILABLE';
        if (challenges && (await this.streak(playerId, at)) > 0) return 'DAILY_CHALLENGE_AVAILABLE';
        return null;
      }
      case 'evening':
        return challenges && (await this.streak(playerId, at)) === 0 && await this.playedDailyRecently(playerId, at)
          ? 'DAILY_CHALLENGE_INCOMPLETE' : null;
      case 'streak':
        return challenges && (await this.streak(playerId, at)) > 0 ? 'DAILY_CHALLENGE_INCOMPLETE' : null;
      case 'weekly_new':
        return this.config.enabled('FEATURE_NOTIFICATION_CHALLENGES') && await this.competedSince(playerId, new Date(at.getTime() - 14 * 86_400_000))
          ? 'WEEKLY_CHALLENGE_AVAILABLE' : null;
      case 'weekly_end':
        return this.config.enabled('FEATURE_NOTIFICATION_CHALLENGES') && await this.weeklyStartedNotDone(playerId, at)
          ? 'WEEKLY_CHALLENGE_EXPIRING' : null;
      default:
        return null;
    }
  }

  /** Active streak that today's daily would extend (last completion yesterday, UTC). */
  private async streak(playerId: string, at: Date): Promise<number> {
    const row = await this.db.onlineDailyStreak.findUnique({ where: { playerId } });
    const yesterday = utcDate(new Date(at.getTime() - 86_400_000));
    return row && row.lastUtcDate === yesterday ? row.currentStreak : 0;
  }

  private async dailyDone(playerId: string, at: Date): Promise<boolean> {
    return (await this.db.dailyCompetitionCompletion.count({ where: { playerId, utcDate: utcDate(at) } })) > 0;
  }

  private async playedDailyRecently(playerId: string, at: Date): Promise<boolean> {
    if (await this.dailyDone(playerId, at)) return false;
    const since = utcDate(new Date(at.getTime() - 14 * 86_400_000));
    return (await this.db.dailyCompetitionCompletion.count({ where: { playerId, utcDate: { gte: since } } })) > 0;
  }

  /** Daily bonus not claimed today, and the player has claimed it before (no nagging non-users). */
  private async dailyRewardOpen(playerId: string, at: Date, requireHistory: boolean): Promise<boolean> {
    const dayStart = new Date(`${utcDate(at)}T00:00:00.000Z`);
    const today = await this.db.rewardedAdGrant.count({ where: { playerId, rewardType: 'daily_bonus', status: 'GRANTED', createdAt: { gte: dayStart } } });
    if (today > 0) return false;
    if (!requireHistory) return true;
    return (await this.db.rewardedAdGrant.count({ where: { playerId, rewardType: 'daily_bonus', status: 'GRANTED' } })) > 0;
  }

  private async competedSince(playerId: string, since: Date): Promise<boolean> {
    return (await this.db.competitiveScore.count({ where: { playerId, acceptedAt: { gte: since } } })) > 0;
  }

  private weekStart(at: Date): Date {
    const midnight = Date.UTC(at.getUTCFullYear(), at.getUTCMonth(), at.getUTCDate());
    return new Date(midnight - ((at.getUTCDay() + 6) % 7) * 86_400_000);
  }

  /** Same objectives as LeaderboardService.weeklyObjectives: started (any progress) but not all targets met. */
  private async weeklyStartedNotDone(playerId: string, at: Date): Promise<boolean> {
    const start = this.weekStart(at);
    const end = new Date(start.getTime() + 7 * 86_400_000);
    const runs = await this.db.competitiveScore.aggregate({ where: { playerId, acceptedAt: { gte: start, lt: end } }, _count: true, _sum: { score: true } });
    const dailies = await this.db.dailyCompetitionCompletion.count({ where: { playerId, utcDate: { gte: utcDate(start), lt: utcDate(end) } } });
    const progress = runs._count + dailies;
    const done = (runs._sum.score ?? 0) >= 50 && runs._count >= 10 && dailies >= 5;
    return progress > 0 && !done;
  }

  // -------------------------------------------------------------- duels

  /** Invitee gets one reminder 2 h before an open invite expires (same dedupe key as the lazy duel path). */
  async duelExpirySweep(now = new Date()): Promise<number> {
    const duels = await this.db.duel.findMany({
      where: { state: 'INVITED', expiresAt: { gt: now, lte: new Date(now.getTime() + 2 * 3_600_000) } },
      select: { id: true, inviteeId: true },
      take: SWEEP_LIMIT,
    });
    for (const duel of duels) {
      await this.db.$transaction((tx) => raiseNotification(tx, duel.inviteeId, 'DUEL_EXPIRING', `duel_expiring:${duel.id}`, { duel_id: duel.id }));
    }
    return duels.length;
  }

  // -------------------------------------------------------- eligibility

  /** Rechecked right before dispatch: state may have changed since the row was queued. */
  async stillEligible(row: { playerId: string; kind: string; payload: Record<string, unknown>; createdAt: Date }): Promise<boolean> {
    const now = new Date();
    if (row.kind.startsWith('RETENTION_')) {
      const state = await this.db.playerEngagementState.findUnique({ where: { playerId: row.playerId } });
      return Boolean(state && state.lastActiveAt <= row.createdAt);
    }
    switch (row.kind) {
      case 'DAILY_CHALLENGE_AVAILABLE':
      case 'DAILY_CHALLENGE_INCOMPLETE':
        return !(await this.dailyDone(row.playerId, now));
      case 'DAILY_REWARD_AVAILABLE':
        return this.dailyRewardOpen(row.playerId, now, false);
      case 'WEEKLY_CHALLENGE_EXPIRING':
        return this.weeklyStartedNotDone(row.playerId, now);
      case 'DUEL_EXPIRING':
      case 'DUEL_INVITE_RECEIVED':
      case 'DUEL_INVITED':
      case 'DUEL_REMATCH_INVITED': {
        if (typeof row.payload.duel_id !== 'string') return true;
        const duel = await this.db.duel.findUnique({ where: { id: row.payload.duel_id }, select: { state: true, expiresAt: true } });
        return Boolean(duel && duel.state === 'INVITED' && duel.expiresAt > now);
      }
      default:
        return true;
    }
  }

  // -------------------------------------------------------------- pruning

  async prune(now = new Date()) {
    const history = new Date(now.getTime() - this.config.notificationHistoryRetentionDays * 86_400_000);
    const log = new Date(now.getTime() - this.config.notificationDeliveryLogRetentionDays * 86_400_000);
    const outbox = await this.db.pushOutbox.deleteMany({
      where: { status: { in: ['SENT', 'SKIPPED', 'EXPIRED', 'DEAD', 'CANCELLED'] }, updatedAt: { lt: history } },
    });
    const events = await this.db.notificationDeliveryEvent.deleteMany({ where: { createdAt: { lt: log } } });
    const inbox = await this.db.socialNotification.deleteMany({ where: { createdAt: { lt: history } } });
    return { outbox: outbox.count, events: events.count, inbox: inbox.count };
  }
}


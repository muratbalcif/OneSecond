import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { validTimezone } from '../notifications/policy';
import { utc } from '../notifications/push.service';

type Status = 'measured' | 'estimated' | 'unavailable';
export interface Metric { value: unknown; status: Status; source: string; note?: string }

const measured = (value: unknown, source: string, note?: string): Metric => ({ value, status: 'measured', source, ...(note ? { note } : {}) });
const estimated = (value: unknown, source: string, note: string): Metric => ({ value, status: 'estimated', source, note });
const unavailable = (note: string): Metric => ({ value: null, status: 'unavailable', source: 'none', note });

const ACTIVITY_NOTE = 'Server-visible activity only (verified runs, matchmaking, logins, OS-40 activity pings); offline play is not counted.';
const MAX_RANGE_DAYS = 92;

export interface DashboardRange { from: Date; to: Date; tz: string }

/**
 * Activity events in [from, to). Every branch is an index range scan.
 * Columns are TIMESTAMP(3) holding UTC: `col AT TIME ZONE 'UTC'` makes them timestamptz independent of the DB session zone.
 */
function activity(from: Date, to: Date): Prisma.Sql {
  return Prisma.sql`
    SELECT "playerId", "issuedAt" AS "at" FROM "CompetitiveRun" WHERE "issuedAt" >= ${utc(from)} AND "issuedAt" < ${utc(to)}
    UNION ALL SELECT "playerId", "createdAt" FROM "MatchTicket" WHERE "createdAt" >= ${utc(from)} AND "createdAt" < ${utc(to)}
    UNION ALL SELECT "playerId", "lastLoginAt" FROM "PlayerCredential" WHERE "lastLoginAt" >= ${utc(from)} AND "lastLoginAt" < ${utc(to)}
    UNION ALL SELECT "playerId", "lastActiveAt" FROM "PlayerEngagementState" WHERE "lastActiveAt" >= ${utc(from)} AND "lastActiveAt" < ${utc(to)}`;
}

@Injectable()
export class AdminDashboardService {
  constructor(private readonly db: PrismaService, private readonly redis: RedisService) {}

  range(query: { from?: string; to?: string; tz?: string }): DashboardRange {
    const to = query.to ? new Date(query.to) : new Date();
    const from = query.from ? new Date(query.from) : new Date(to.getTime() - 7 * 86_400_000);
    const tz = query.tz ?? 'UTC';
    if (Number.isNaN(from.getTime()) || Number.isNaN(to.getTime()) || from >= to) throw new ApiError(400, 'INVALID_RANGE', 'from must be before to.');
    if (to.getTime() - from.getTime() > MAX_RANGE_DAYS * 86_400_000) throw new ApiError(400, 'RANGE_TOO_LONG', `Ranges are limited to ${MAX_RANGE_DAYS} days.`);
    if (!validTimezone(tz)) throw new ApiError(400, 'INVALID_TIMEZONE', 'tz must be an IANA time zone.');
    return { from, to, tz };
  }

  /** Heavy reads run with a statement timeout so admin traffic cannot hold gameplay connections for long. */
  private bounded<T>(work: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    return this.db.$transaction(async (tx) => {
      await tx.$executeRawUnsafe(`SET LOCAL statement_timeout = '8s'`);
      return work(tx);
    }, { timeout: 20_000 });
  }

  async overview(range: DashboardRange) {
    const { from, to, tz } = range;
    return this.bounded(async (tx) => {
      const day = 86_400_000;
      const count = async (sql: Prisma.Sql) => Number((await tx.$queryRaw<{ n: bigint }[]>(sql))[0]?.n ?? 0);
      const distinctActive = (start: Date) => count(Prisma.sql`SELECT count(DISTINCT "playerId")::bigint AS n FROM (${activity(start, to)}) a`);
      const [players, usernameAccounts, deleting, bots, activeBots, registrations, guestInstalls, dau, wau, mau] = await Promise.all([
        tx.player.count({ where: { deletingAt: null } }),
        tx.playerCredential.count(),
        tx.player.count({ where: { deletingAt: { not: null } } }),
        tx.botPlayer.count(),
        tx.botPlayer.count({ where: { active: true } }),
        tx.player.count({ where: { createdAt: { gte: from, lt: to } } }),
        count(Prisma.sql`SELECT count(DISTINCT d."deviceId")::bigint AS n FROM "PlayerDevice" d
          WHERE NOT EXISTS (SELECT 1 FROM "PlayerCredential" c WHERE c."playerId" = d."playerId")`),
        distinctActive(new Date(to.getTime() - day)),
        distinctActive(new Date(to.getTime() - 7 * day)),
        distinctActive(new Date(to.getTime() - 30 * day)),
      ]);
      const runs = await tx.$queryRaw<{ status: string; ranked: boolean; n: bigint }[]>`
        SELECT r."status", (e."id" IS NOT NULL) AS "ranked", count(*)::bigint AS n
        FROM "CompetitiveRun" r LEFT JOIN "RankedRatingEvent" e ON e."competitiveRunId" = r."id"
        WHERE r."issuedAt" >= ${utc(from)} AND r."issuedAt" < ${utc(to)} GROUP BY 1, 2`;
      const rankedPlayers = await count(Prisma.sql`SELECT count(DISTINCT r."playerId")::bigint AS n FROM "CompetitiveRun" r
        JOIN "RankedRatingEvent" e ON e."competitiveRunId" = r."id" WHERE r."issuedAt" >= ${utc(from)} AND r."issuedAt" < ${utc(to)}`);
      const activeDuels = await tx.duel.count({ where: { state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS'] } } });
      const fromDate = from.toISOString().slice(0, 10);
      const toDate = to.toISOString().slice(0, 10);
      const dailyCompletions = await tx.dailyCompetitionCompletion.count({ where: { utcDate: { gte: fromDate, lte: toDate } } });
      const season = await tx.competitiveSeason.findFirst({ where: { status: { in: ['ACTIVE', 'FINALIZING'] } }, select: { id: true, code: true } });
      const seasonPlayers = season ? await tx.seasonPlayerRating.count({ where: { seasonId: season.id, verifiedMatches: { gt: 0 } } }) : 0;
      const sc = await tx.$queryRaw<{ type: string; source: string; total: bigint; n: bigint }[]>`
        SELECT "transactionType" AS "type", "sourceType" AS "source", sum("amount")::bigint AS total, count(*)::bigint AS n
        FROM "CurrencyTransaction" WHERE "createdAt" >= ${from.toISOString()}::timestamptz AND "createdAt" < ${to.toISOString()}::timestamptz GROUP BY 1, 2`;
      const purchases = await tx.monetizationPurchase.groupBy({ by: ['status'], where: { createdAt: { gte: from, lt: to } }, _count: { _all: true } });
      const ads = await tx.rewardedAdGrant.groupBy({ by: ['rewardType', 'status'], where: { createdAt: { gte: from, lt: to } }, _count: { _all: true } });
      const notifications = await tx.notificationDeliveryEvent.groupBy({ by: ['kind'], where: { createdAt: { gte: from, lt: to } }, _count: { _all: true } });
      const series = await tx.$queryRaw<{ day: string; registrations: bigint; active: bigint }[]>`
        WITH days AS (
          SELECT to_char(("at" AT TIME ZONE 'UTC') AT TIME ZONE ${tz}, 'YYYY-MM-DD') AS day, "playerId" FROM (${activity(from, to)}) a
        ), regs AS (
          SELECT to_char(("createdAt" AT TIME ZONE 'UTC') AT TIME ZONE ${tz}, 'YYYY-MM-DD') AS day, count(*)::bigint AS n
          FROM "Player" WHERE "createdAt" >= ${utc(from)} AND "createdAt" < ${utc(to)} GROUP BY 1
        )
        SELECT d.day, COALESCE(r.n, 0)::bigint AS registrations, count(DISTINCT d."playerId")::bigint AS active
        FROM days d LEFT JOIN regs r ON r.day = d.day GROUP BY d.day, r.n ORDER BY d.day`;
      const sum = (...types: string[]) => sc.filter((row) => types.includes(row.type)).reduce((total, row) => total + Number(row.total), 0);
      return {
        range: { from: from.toISOString(), to: to.toISOString(), tz },
        players: {
          total: measured(players, 'Player (not deleting)'),
          username_accounts: measured(usernameAccounts, 'PlayerCredential'),
          pending_deletion: measured(deleting, 'Player.deletingAt'),
          guest_installations: estimated(guestInstalls, 'PlayerDevice without credential', 'Only installations that registered a device (OS-40); offline-only guests are invisible.'),
          synthetic_bots: measured({ total: bots, active: activeBots }, 'BotPlayer (separate table, never counted as players)'),
          new_registrations: measured(registrations, 'Player.createdAt'),
        },
        activity: {
          dau: estimated(dau, 'activity union', ACTIVITY_NOTE),
          wau: estimated(wau, 'activity union', ACTIVITY_NOTE),
          mau: estimated(mau, 'activity union', ACTIVITY_NOTE),
          active_sessions: unavailable('The client does not report sessions to the server.'),
          average_session_duration: unavailable('The client does not report sessions to the server.'),
          average_games_per_session: unavailable('The client does not report sessions to the server.'),
          daily: estimated(series.map((row) => ({ day: row.day, registrations: Number(row.registrations), active: Number(row.active) })), 'activity union', ACTIVITY_NOTE),
        },
        games: {
          server_verified_runs: measured(runs.map((row) => ({ status: row.status, ranked: row.ranked, count: Number(row.n) })), 'CompetitiveRun', 'Ranked, duels and official daily challenges only.'),
          all_games_played: unavailable('Casual games are played offline and are not reported per game.'),
          ranked_participants: measured(rankedPlayers, 'RankedRatingEvent'),
          active_duels: measured(activeDuels, 'Duel.state'),
          daily_challenge_completions: measured(dailyCompletions, 'DailyCompetitionCompletion (UTC days)'),
          season_participants: measured(season ? { season: season.code, players: seasonPlayers } : null, 'SeasonPlayerRating.verifiedMatches > 0'),
        },
        economy: {
          sc_issued: measured(sum('EARN', 'CREDIT'), 'CurrencyTransaction EARN and CREDIT'),
          sc_spent: measured(sum('SPEND', 'DEBIT'), 'CurrencyTransaction SPEND and DEBIT'),
          sc_by_source: measured(sc.map((row) => ({ type: row.type, source: row.source, amount: Number(row.total), count: Number(row.n) })), 'CurrencyTransaction'),
          purchases: measured(purchases.map((row) => ({ status: row.status, count: row._count._all })), 'MonetizationPurchase'),
          purchase_revenue: unavailable('Revenue lives in the MZG Studio purchase ledger and the stores.'),
        },
        ads: {
          rewarded_grants: measured(ads.map((row) => ({ reward_type: row.rewardType, status: row.status, count: row._count._all })), 'RewardedAdGrant (AdMob SSV)'),
          requests_impressions_failures: unavailable('Ad requests and impressions are client-side; they are not sent to the server.'),
          revenue: unavailable('AdMob revenue is only available in the AdMob console.'),
        },
        notifications: measured(notifications.map((row) => ({ kind: row.kind, count: row._count._all })), 'NotificationDeliveryEvent'),
        retention: await this.retention(tx, range),
      };
    });
  }

  /** Cohort = players created in [from, to); retained on day N if they had server-visible activity on that day. */
  private async retention(tx: Prisma.TransactionClient, { from, to }: DashboardRange) {
    const day = 86_400_000;
    const out: Record<string, Metric> = {};
    for (const n of [1, 7, 30]) {
      const cohortEnd = new Date(Math.min(to.getTime(), Date.now() - (n + 1) * day));
      if (cohortEnd <= from) { out[`d${n}`] = unavailable(`No cohort in range is old enough for D${n}.`); continue; }
      const rows = await tx.$queryRaw<{ cohort: bigint; retained: bigint }[]>`
        WITH cohort AS (SELECT "id", "createdAt" FROM "Player" WHERE "createdAt" >= ${utc(from)} AND "createdAt" < ${utc(cohortEnd)}),
        act AS (${activity(new Date(from.getTime() + n * day), new Date(cohortEnd.getTime() + (n + 1) * day))})
        SELECT (SELECT count(*) FROM cohort)::bigint AS cohort,
          (SELECT count(DISTINCT c."id") FROM cohort c JOIN act a ON a."playerId" = c."id"
            AND a."at" >= c."createdAt" + make_interval(days => ${n}::int) AND a."at" < c."createdAt" + make_interval(days => ${n + 1}::int))::bigint AS retained`;
      const cohort = Number(rows[0]?.cohort ?? 0);
      const retained = Number(rows[0]?.retained ?? 0);
      out[`d${n}`] = estimated({ cohort, retained, rate: cohort ? Math.round((retained / cohort) * 10_000) / 100 : null }, 'activity union', ACTIVITY_NOTE);
    }
    return out;
  }

  async health() {
    const started = Date.now();
    const db = await this.db.$queryRaw`SELECT 1`.then(() => ({ ok: true, latency_ms: Date.now() - started })).catch(() => ({ ok: false, latency_ms: null }));
    const redisStarted = Date.now();
    const redis = await (this.redis.client.isReady ? this.redis.client.ping() : Promise.reject(new Error('down')))
      .then(() => ({ ok: true, latency_ms: Date.now() - redisStarted })).catch(() => ({ ok: false, latency_ms: null }));
    const [pending, oldest, dead, blocked, failedJobs, failedRewards] = await Promise.all([
      this.db.pushOutbox.count({ where: { status: 'PENDING', availableAt: { lte: new Date() } } }),
      this.db.pushOutbox.findFirst({ where: { status: 'PENDING', availableAt: { lte: new Date() } }, orderBy: { availableAt: 'asc' }, select: { availableAt: true } }),
      this.db.pushOutbox.count({ where: { status: 'DEAD', updatedAt: { gte: new Date(Date.now() - 86_400_000) } } }),
      this.db.pushOutbox.count({ where: { status: 'BLOCKED' } }),
      this.db.seasonFinalizationJob.count({ where: { status: { notIn: ['COMPLETED', 'RUNNING'] } } }),
      this.db.seasonReward.count({ where: { status: 'FAILED' } }),
    ]);
    return {
      api: { ok: true, uptime_seconds: Math.round(process.uptime()) },
      database: db,
      redis,
      notification_worker: measured({
        due_pending: pending, oldest_due_age_seconds: oldest ? Math.round((Date.now() - oldest.availableAt.getTime()) / 1000) : 0,
        dead_last_24h: dead, blocked,
      }, 'PushOutbox', 'A growing oldest_due_age means the worker is off or stuck (NOTIFICATION_WORKER_ENABLED).'),
      seasons: measured({ failed_finalization_jobs: failedJobs, failed_reward_grants: failedRewards }, 'SeasonFinalizationJob / SeasonReward'),
    };
  }
}

import { BadRequestException, Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { BotsService } from '../bots/bots.service';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import { partition, supports } from '../competitive-runs/rules';
import { LeaderboardQuery } from './leaderboards.dto';

const CACHE_TTL_SECONDS = 20;
const MAX_LEVEL = 100;
const BASE_LEVEL_XP = 100;
const LINEAR_LEVEL_XP = 25;
const QUADRATIC_LEVEL_XP = 5;

export interface LeaderboardEntry {
  public_code: string;
  display_name: string;
  avatar_id: string;
  country: string;
  level: number;
  score: number;
  rank: number;
  position: number;
  is_bot?: boolean;
}

type View = 'page' | 'self' | 'near';

interface RawEntry {
  public_code: string;
  display_name: string;
  avatar_id: string;
  country: string;
  total_xp: number;
  score: number;
  rank: number;
  position: number;
}

@Injectable()
export class LeaderboardService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly redis: RedisService,
    private readonly bots: BotsService,
  ) {}

  async board(playerId: string, query: LeaderboardQuery, view: View = 'page') {
    if ((query.board ?? 'score') === 'rp') return this.rpBoard(playerId, query, view);
    const scope = query.scope ?? 'global';
    this.config.require(scope === 'country' ? 'FEATURE_COUNTRY_LEADERBOARDS'
      : scope === 'friends' ? 'FEATURE_FRIENDS' : 'FEATURE_GLOBAL_LEADERBOARDS');
    if (!query.mode_id || !query.duration_ms) throw new BadRequestException('UNSUPPORTED_RULESET');
    const cfg = {
      mode_id: query.mode_id,
      duration_ms: Number(query.duration_ms),
      category_id: query.category_id,
      challenge_id: query.challenge_id,
      ruleset_version: Number(query.ruleset_version ?? '1'),
      client_version: query.client_version ?? '1.0',
      capability_partition: query.capability_partition ?? 'one_handed',
      assistance_partition: query.assistance_partition ?? 'standard',
    };
    if (!supports(cfg)) throw new BadRequestException('UNSUPPORTED_RULESET');
    const part = partition(cfg);
    const from = await this.timeWindow(query);
    const player = await this.db.player.findUnique({ where: { id: playerId }, include: { profile: true } });
    const mine = player?.publicCode ?? '';
    const country = query.country ?? player?.profile?.country ?? '';
    const botVersion = await this.bots.version();
    const cacheKey = await this.cacheKey(part, scope, country, query.period ?? 'all_time',
      query.season_id ?? '', view, query.cursor ?? '', playerId, botVersion);
    const cached = await this.readCache(cacheKey);
    if (cached) return cached;

    const scopeFilter = scope === 'country' ? Prisma.sql`AND p."country" = ${country}`
      : scope === 'friends' ? Prisma.sql`AND (s."playerId" = ${playerId}::uuid OR EXISTS (
        SELECT 1 FROM "Friendship" f WHERE
          (f."lowId" = ${playerId}::uuid AND f."highId" = s."playerId") OR
          (f."highId" = ${playerId}::uuid AND f."lowId" = s."playerId")
      ))` : Prisma.empty;

    const bestCte = Prisma.sql`
      SELECT u."publicCode" public_code, COALESCE(p."displayName", '') display_name,
        COALESCE(p."avatarId", 'avatar_default') avatar_id,
        COALESCE(p."country", '') country,
        COALESCE((prog."snapshot"->'profile'->>'total_xp')::int, 0) total_xp,
        MAX(s."score") score
      FROM "CompetitiveScore" s
      JOIN "Player" u ON u."id" = s."playerId"
      LEFT JOIN "PlayerProfile" p ON p."playerId" = s."playerId"
      LEFT JOIN "PlayerProgression" prog ON prog."playerId" = s."playerId"
      WHERE u."deletingAt" IS NULL AND s."partition" = ${part}
        AND s."acceptedAt" >= ${from.start} AND s."acceptedAt" < ${from.end}
        AND (COALESCE(p."publicProfile", false) OR s."playerId" = ${playerId}::uuid)
        AND NOT EXISTS (SELECT 1 FROM "PlayerBlock" b WHERE
          (b."blockerId" = ${playerId}::uuid AND b."blockedId" = s."playerId") OR
          (b."blockedId" = ${playerId}::uuid AND b."blockerId" = s."playerId"))
        ${scopeFilter}
      GROUP BY u."publicCode", p."displayName", p."avatarId", p."country", prog."snapshot"
    `;

    const includeBots = view === 'page' && scope !== 'friends'
      && this.config.enabled('FEATURE_BOT_LEADERBOARDS');
    if (includeBots) {
      const realRows = await this.db.$queryRaw<RawEntry[]>(Prisma.sql`
        WITH best AS (${bestCte})
        SELECT *, 0::integer rank, 0::integer position FROM best
        ORDER BY score DESC, public_code LIMIT 500
      `);
      const realCount = realRows.length;
      const visibleBots = this.bots.visibleBotCount(realCount);
      const botRows = await this.bots.boardRows({
        partition: part,
        period: query.period ?? 'all_time',
        country: scope === 'country' ? country : undefined,
        limit: visibleBots,
      });
      const merged = this.mergeEntries(
        realRows.map((row) => ({
          public_code: row.public_code,
          display_name: row.display_name,
          avatar_id: row.avatar_id,
          country: row.country,
          level: levelFor(Number(row.total_xp) || 0),
          score: row.score,
          is_bot: false,
        })),
        botRows,
        query.cursor,
      );
      await this.writeCache(cacheKey, merged);
      return merged;
    }

    let window = Prisma.sql`TRUE`;
    if (view === 'self') window = Prisma.sql`public_code = ${mine}`;
    else if (view === 'near') window = Prisma.sql`
      position BETWEEN (SELECT position - 5 FROM ranked WHERE public_code = ${mine})
      AND (SELECT position + 5 FROM ranked WHERE public_code = ${mine})`;
    else if (query.cursor) {
      const cursor = this.parseCursor(query.cursor);
      window = Prisma.sql`(score < ${cursor.score} OR (score = ${cursor.score} AND public_code > ${cursor.code}))`;
    }

    const rows = await this.db.$queryRaw<RawEntry[]>(Prisma.sql`
      WITH best AS (${bestCte}), ranked AS (
        SELECT *, (RANK() OVER (ORDER BY score DESC))::integer rank,
          (ROW_NUMBER() OVER (ORDER BY score DESC, public_code))::integer position FROM best
      )
      SELECT * FROM ranked WHERE ${window}
      ORDER BY score DESC, public_code LIMIT 101
    `);

    const entries: LeaderboardEntry[] = rows.slice(0, 100).map((row) => ({
      public_code: row.public_code,
      display_name: row.display_name,
      avatar_id: row.avatar_id,
      country: row.country,
      level: levelFor(Number(row.total_xp) || 0),
      score: row.score,
      rank: row.rank,
      position: row.position,
      is_bot: false,
    }));
    const last = entries[Math.min(100, rows.length) - 1];
    const payload = {
      entries,
      next_cursor: view === 'page' && rows.length > 100 && last
        ? Buffer.from(JSON.stringify([last.score, last.public_code])).toString('base64url') : null,
    };
    await this.writeCache(cacheKey, payload);
    return payload;
  }

  async seasonBoard(playerId: string, seasonId: string, query: {
    scope: string; country?: string; cursor?: string; view: View; immutable?: boolean;
  }) {
    this.config.require('FEATURE_SEASONS');
    const scope = query.scope ?? 'global';
    this.config.require(scope === 'country' ? 'FEATURE_COUNTRY_LEADERBOARDS'
      : scope === 'friends' ? 'FEATURE_FRIENDS' : 'FEATURE_GLOBAL_LEADERBOARDS');
    const view = query.view ?? 'page';
    const player = await this.db.player.findUnique({ where: { id: playerId }, include: { profile: true } });
    const mine = player?.publicCode ?? '';
    const country = query.country ?? player?.profile?.country ?? '';
    const part = `season-rp:${seasonId}`;
    const cacheKey = await this.cacheKey(part, scope, country, 'seasonal', seasonId, view, query.cursor ?? '', playerId);
    if (!query.immutable) {
      const cached = await this.readCache(cacheKey);
      if (cached) return cached;
    } else {
      const snapKey = `os:lb:snap:${part}:${scope}:${country || '-'}`;
      const snap = await this.readCache(snapKey);
      if (snap && view === 'page' && !query.cursor) return snap;
    }

    const ratingCol = query.immutable
      ? Prisma.sql`COALESCE(r."finalRating", r."currentRating")`
      : Prisma.sql`r."currentRating"`;
    const leagueCol = query.immutable
      ? Prisma.sql`COALESCE(r."finalLeague", r."currentLeague")`
      : Prisma.sql`r."currentLeague"`;

    const scopeFilter = scope === 'country' ? Prisma.sql`AND p."country" = ${country}`
      : scope === 'friends' ? Prisma.sql`AND (r."playerId" = ${playerId}::uuid OR EXISTS (
        SELECT 1 FROM "Friendship" f WHERE
          (f."lowId" = ${playerId}::uuid AND f."highId" = r."playerId") OR
          (f."highId" = ${playerId}::uuid AND f."lowId" = r."playerId")
      ))` : Prisma.empty;

    let window = Prisma.sql`TRUE`;
    if (view === 'self') window = Prisma.sql`public_code = ${mine}`;
    else if (view === 'near') window = Prisma.sql`
      position BETWEEN (SELECT position - 5 FROM ranked WHERE public_code = ${mine})
      AND (SELECT position + 5 FROM ranked WHERE public_code = ${mine})`;
    else if (query.cursor) {
      const cursor = this.parseCursor(query.cursor);
      window = Prisma.sql`(score < ${cursor.score} OR (score = ${cursor.score} AND public_code > ${cursor.code}))`;
    }

    const rows = await this.db.$queryRaw<Array<RawEntry & { league: string; matches: number; frame_id: string }>>(Prisma.sql`
      WITH best AS (
        SELECT u."publicCode" public_code, COALESCE(p."displayName", '') display_name,
          COALESCE(p."avatarId", 'avatar_default') avatar_id,
          COALESCE(CASE WHEN COALESCE(p."showCountry", true) THEN p."country" ELSE '' END, '') country,
          COALESCE((prog."snapshot"->'profile'->>'total_xp')::int, 0) total_xp,
          (${ratingCol})::int score,
          (${leagueCol})::text league,
          r."verifiedMatches"::int matches,
          COALESCE(loadout."payload"->>'frame_id', 'frame_default') frame_id
        FROM "SeasonPlayerRating" r
        JOIN "Player" u ON u."id" = r."playerId"
        LEFT JOIN "PlayerProfile" p ON p."playerId" = r."playerId"
        LEFT JOIN "PlayerProgression" prog ON prog."playerId" = r."playerId"
        LEFT JOIN "CosmeticLoadout" loadout ON loadout."playerId" = r."playerId"
        WHERE u."deletingAt" IS NULL AND r."seasonId" = ${seasonId}::uuid AND r."verifiedMatches" > 0
          AND (COALESCE(p."publicProfile", false) OR r."playerId" = ${playerId}::uuid)
          AND NOT EXISTS (SELECT 1 FROM "PlayerBlock" b WHERE
            (b."blockerId" = ${playerId}::uuid AND b."blockedId" = r."playerId") OR
            (b."blockedId" = ${playerId}::uuid AND b."blockerId" = r."playerId"))
          ${scopeFilter}
      ), ranked AS (
        SELECT *, (RANK() OVER (ORDER BY score DESC))::integer rank,
          (ROW_NUMBER() OVER (ORDER BY score DESC, public_code))::integer position FROM best
      )
      SELECT * FROM ranked WHERE ${window}
      ORDER BY score DESC, public_code LIMIT 101
    `);

    const entries = rows.slice(0, 100).map((row) => ({
      public_code: row.public_code,
      display_name: row.display_name,
      avatar_id: row.avatar_id,
      frame_id: row.frame_id,
      country: row.country,
      level: levelFor(Number(row.total_xp) || 0),
      score: row.score,
      rating_points: row.score,
      league: row.league,
      verified_matches: row.matches,
      rank: row.rank,
      position: row.position,
    }));
    const last = entries[Math.min(100, rows.length) - 1];
    const payload = {
      season_id: seasonId,
      entries,
      next_cursor: view === 'page' && rows.length > 100 && last
        ? Buffer.from(JSON.stringify([last.score, last.public_code])).toString('base64url') : null,
    };
    if (query.immutable && view === 'page' && !query.cursor) {
      await this.writeCache(`os:lb:snap:${part}:${scope}:${country || '-'}`, payload);
    } else {
      await this.writeCache(cacheKey, payload);
    }
    return payload;
  }

  async rpBoard(playerId: string, query: LeaderboardQuery, view: View = 'page') {
    const scope = query.scope ?? 'global';
    this.config.require('FEATURE_RANKED_PLAY');
    this.config.require(scope === 'country' ? 'FEATURE_COUNTRY_LEADERBOARDS'
      : scope === 'friends' ? 'FEATURE_FRIENDS' : 'FEATURE_GLOBAL_LEADERBOARDS');
    if (query.period === 'seasonal' && query.season_id) {
      return this.seasonBoard(playerId, query.season_id, {
        scope, country: query.country, cursor: query.cursor, view,
      });
    }
    if (query.period && query.period !== 'all_time') {
      throw new BadRequestException('UNSUPPORTED_PERIOD');
    }
    const player = await this.db.player.findUnique({ where: { id: playerId }, include: { profile: true } });
    const mine = player?.publicCode ?? '';
    const country = query.country ?? player?.profile?.country ?? '';
    const botVersion = await this.bots.version();
    const cacheKey = await this.cacheKey('ranked-rp', scope, country, 'all_time', '', view, query.cursor ?? '', playerId, botVersion);
    const cached = await this.readCache(cacheKey);
    if (cached) return cached;

    const friendsFilter = scope === 'country' ? Prisma.sql`AND p."country" = ${country}`
      : scope === 'friends' ? Prisma.sql`AND (r."playerId" = ${playerId}::uuid OR EXISTS (
        SELECT 1 FROM "Friendship" f WHERE
          (f."lowId" = ${playerId}::uuid AND f."highId" = r."playerId") OR
          (f."highId" = ${playerId}::uuid AND f."lowId" = r."playerId")
      ))` : Prisma.empty;

    const includeBots = view === 'page' && scope !== 'friends'
      && this.config.enabled('FEATURE_BOT_LEADERBOARDS');
    if (includeBots) {
      const realRows = await this.db.$queryRaw<RawEntry[]>(Prisma.sql`
        SELECT u."publicCode" public_code, COALESCE(p."displayName", '') display_name,
          COALESCE(p."avatarId", 'avatar_default') avatar_id,
          COALESCE(p."country", '') country,
          COALESCE((prog."snapshot"->'profile'->>'total_xp')::int, 0) total_xp,
          r."ratingPoints" score,
          0::integer rank, 0::integer position
        FROM "RankedRating" r
        JOIN "Player" u ON u."id" = r."playerId"
        LEFT JOIN "PlayerProfile" p ON p."playerId" = r."playerId"
        LEFT JOIN "PlayerProgression" prog ON prog."playerId" = r."playerId"
        WHERE u."deletingAt" IS NULL AND r."totalMatches" > 0
          AND (COALESCE(p."publicProfile", false) OR r."playerId" = ${playerId}::uuid)
          AND NOT EXISTS (SELECT 1 FROM "PlayerBlock" b WHERE
            (b."blockerId" = ${playerId}::uuid AND b."blockedId" = r."playerId") OR
            (b."blockedId" = ${playerId}::uuid AND b."blockerId" = r."playerId"))
          ${friendsFilter}
        ORDER BY score DESC, public_code LIMIT 500
      `);
      const visibleBots = this.bots.visibleBotCount(realRows.length);
      const botRows = await this.bots.rpBoardRows({
        country: scope === 'country' ? country : undefined,
        limit: visibleBots,
      });
      const merged = this.mergeEntries(
        realRows.map((row) => ({
          public_code: row.public_code,
          display_name: row.display_name,
          avatar_id: row.avatar_id,
          country: row.country,
          level: levelFor(Number(row.total_xp) || 0),
          score: row.score,
          is_bot: false,
        })),
        botRows,
        query.cursor,
      );
      await this.writeCache(cacheKey, merged);
      return merged;
    }

    let window = Prisma.sql`TRUE`;
    if (view === 'self') window = Prisma.sql`public_code = ${mine}`;
    else if (view === 'near') window = Prisma.sql`
      position BETWEEN (SELECT position - 5 FROM ranked WHERE public_code = ${mine})
      AND (SELECT position + 5 FROM ranked WHERE public_code = ${mine})`;
    else if (query.cursor) {
      const cursor = this.parseCursor(query.cursor);
      window = Prisma.sql`(score < ${cursor.score} OR (score = ${cursor.score} AND public_code > ${cursor.code}))`;
    }

    const rows = await this.db.$queryRaw<RawEntry[]>(Prisma.sql`
      WITH best AS (
        SELECT u."publicCode" public_code, COALESCE(p."displayName", '') display_name,
          COALESCE(p."avatarId", 'avatar_default') avatar_id,
          COALESCE(p."country", '') country,
          COALESCE((prog."snapshot"->'profile'->>'total_xp')::int, 0) total_xp,
          r."ratingPoints" score
        FROM "RankedRating" r
        JOIN "Player" u ON u."id" = r."playerId"
        LEFT JOIN "PlayerProfile" p ON p."playerId" = r."playerId"
        LEFT JOIN "PlayerProgression" prog ON prog."playerId" = r."playerId"
        WHERE u."deletingAt" IS NULL AND r."totalMatches" > 0
          AND (COALESCE(p."publicProfile", false) OR r."playerId" = ${playerId}::uuid)
          AND NOT EXISTS (SELECT 1 FROM "PlayerBlock" b WHERE
            (b."blockerId" = ${playerId}::uuid AND b."blockedId" = r."playerId") OR
            (b."blockedId" = ${playerId}::uuid AND b."blockerId" = r."playerId"))
          ${friendsFilter}
      ), ranked AS (
        SELECT *, (RANK() OVER (ORDER BY score DESC))::integer rank,
          (ROW_NUMBER() OVER (ORDER BY score DESC, public_code))::integer position FROM best
      )
      SELECT * FROM ranked WHERE ${window}
      ORDER BY score DESC, public_code LIMIT 101
    `);

    const entries: LeaderboardEntry[] = rows.slice(0, 100).map((row) => ({
      public_code: row.public_code,
      display_name: row.display_name,
      avatar_id: row.avatar_id,
      country: row.country,
      level: levelFor(Number(row.total_xp) || 0),
      score: row.score,
      rank: row.rank,
      position: row.position,
      is_bot: false,
    }));
    const last = entries[Math.min(100, rows.length) - 1];
    const payload = {
      entries,
      next_cursor: view === 'page' && rows.length > 100 && last
        ? Buffer.from(JSON.stringify([last.score, last.public_code])).toString('base64url') : null,
    };
    await this.writeCache(cacheKey, payload);
    return payload;
  }

  async weeklyObjectives(playerId: string) {
    const now = new Date();
    const midnight = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
    const startsAt = new Date(midnight - (now.getUTCDay() + 6) % 7 * 86_400_000);
    const endsAt = new Date(startsAt.getTime() + 7 * 86_400_000);
    const [runs, completions] = await this.db.$transaction([
      this.db.competitiveScore.aggregate({
        where: { playerId, acceptedAt: { gte: startsAt, lt: endsAt } },
        _count: true, _sum: { score: true },
      }),
      this.db.dailyCompetitionCompletion.count({
        where: { playerId, utcDate: { gte: startsAt.toISOString().slice(0, 10), lt: endsAt.toISOString().slice(0, 10) } },
      }),
    ]);
    return {
      challenge_id: `ranked-weekly:${startsAt.toISOString().slice(0, 10)}:v1`,
      starts_at: startsAt, ends_at: endsAt, competitive: true, objectives: [
        { id: 'verified_rounds', target: 50, progress: runs._sum.score ?? 0 },
        { id: 'verified_runs', target: 10, progress: runs._count },
        { id: 'daily_completions', target: 5, progress: completions },
      ],
    };
  }

  async invalidatePartition(part: string): Promise<void> {
    try {
      await this.redis.client.incr(`os:lb:ver:${part}`);
    } catch {
      /* cache invalidation is best-effort; rankings remain correct from PostgreSQL */
    }
  }

  async invalidateFriends(playerId: string): Promise<void> {
    try {
      await this.redis.client.incr(`os:lb:ver:friends:${playerId}`);
    } catch {
      /* best effort */
    }
  }

  private parseCursor(cursor: string) {
    try {
      const [score, code]: unknown[] = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
      if (typeof score === 'number' && Number.isSafeInteger(score) && score >= 0 && score <= 1_000_000
        && typeof code === 'string' && /^[a-z0-9-]{1,32}$/i.test(code)) return { score, code };
    } catch { /* malformed cursors share the same public error */ }
    throw new BadRequestException('INVALID_CURSOR');
  }

  private async timeWindow(query: LeaderboardQuery) {
    const now = new Date();
    const midnight = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
    const end = new Date('9999-12-31T23:59:59.999Z');
    if (query.period === 'daily') return { start: midnight, end };
    if (query.period === 'weekly') {
      return { start: new Date(midnight.getTime() - (midnight.getUTCDay() + 6) % 7 * 86_400_000), end };
    }
    if (query.period === 'monthly') {
      return { start: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)), end };
    }
    if (query.period === 'seasonal') {
      this.config.require('FEATURE_SEASONS');
      const season = await this.db.competitiveSeason.findFirst({
        where: query.season_id
          ? { id: query.season_id }
          : { startsAt: { lte: now }, endsAt: { gt: now } },
      });
      if (!season) throw new BadRequestException('UNKNOWN_SEASON');
      return { start: season.startsAt, end: season.endsAt };
    }
    return { start: new Date(0), end };
  }

  private mergeEntries(
    reals: Array<Omit<LeaderboardEntry, 'rank' | 'position'> & { is_bot?: boolean }>,
    bots: Array<Omit<LeaderboardEntry, 'rank' | 'position'> & { is_bot: true }>,
    cursor?: string,
  ): { entries: LeaderboardEntry[]; next_cursor: string | null } {
    const combined = [...reals, ...bots].sort((a, b) => {
      if (b.score !== a.score) return b.score - a.score;
      return a.public_code.localeCompare(b.public_code);
    });
    let start = 0;
    if (cursor) {
      const parsed = this.parseCursor(cursor);
      start = combined.findIndex((row) => row.score < parsed.score
        || (row.score === parsed.score && row.public_code > parsed.code));
      if (start < 0) start = combined.length;
    }
    const slice = combined.slice(start, start + 101);
    let previousScore: number | null = null;
    let previousRank = 0;
    const entries: LeaderboardEntry[] = slice.slice(0, 100).map((row, index) => {
      const absolute = start + index;
      if (previousScore === null || row.score !== previousScore) {
        previousRank = absolute + 1;
        previousScore = row.score;
      }
      return {
        ...row,
        is_bot: Boolean(row.is_bot),
        rank: previousRank,
        position: absolute + 1,
      };
    });
    const last = entries[entries.length - 1];
    return {
      entries,
      next_cursor: slice.length > 100 && last
        ? Buffer.from(JSON.stringify([last.score, last.public_code])).toString('base64url')
        : null,
    };
  }

  private async cacheKey(
    part: string, scope: string, country: string, period: string,
    seasonId: string, view: string, cursor: string, playerId: string,
    botVersion = '0',
  ): Promise<string> {
    let version = '0';
    let friendsVersion = '0';
    try {
      version = (await this.redis.client.get(`os:lb:ver:${part}`)) ?? '0';
      if (scope === 'friends') {
        friendsVersion = (await this.redis.client.get(`os:lb:ver:friends:${playerId}`)) ?? '0';
      }
    } catch { /* fall through to unversioned key */ }
    return [
      'os:lb', version, friendsVersion, botVersion, part, scope, country || '-', period, seasonId || '-',
      view, cursor || '-', playerId,
    ].join(':');
  }

  private async readCache(key: string): Promise<{ entries: LeaderboardEntry[]; next_cursor: string | null } | null> {
    try {
      const raw = await this.redis.client.get(key);
      if (!raw) return null;
      const parsed: unknown = JSON.parse(raw);
      if (!parsed || typeof parsed !== 'object' || !Array.isArray((parsed as { entries?: unknown }).entries)) {
        return null;
      }
      return parsed as { entries: LeaderboardEntry[]; next_cursor: string | null };
    } catch {
      return null;
    }
  }

  private async writeCache(
    key: string,
    payload: { entries: LeaderboardEntry[]; next_cursor: string | null },
  ): Promise<void> {
    try {
      await this.redis.client.set(key, JSON.stringify(payload), { EX: CACHE_TTL_SECONDS });
    } catch {
      /* cache write is best-effort */
    }
  }
}

export function levelFor(xp: number): number {
  let total = 0;
  const safe = Number.isFinite(xp) ? Math.max(0, Math.floor(xp)) : 0;
  for (let index = 0; index < MAX_LEVEL - 1; index += 1) {
    total += BASE_LEVEL_XP + LINEAR_LEVEL_XP * index + QUADRATIC_LEVEL_XP * index * index;
    if (safe < total) return index + 1;
  }
  return MAX_LEVEL;
}

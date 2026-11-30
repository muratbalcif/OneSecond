import { BadRequestException, Controller, Get, Injectable, Query, UseGuards } from '@nestjs/common';
import { IsIn, IsOptional, IsString, Length, Matches } from 'class-validator';
import { Prisma } from '@prisma/client';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { partition, supports } from '../competitive-runs/rules';

const ALL_TIMES = ['all_time', 'daily', 'weekly', 'monthly', 'seasonal'];
const SCOPES = ['global', 'country', 'friends'];

export class LeaderboardQuery {
  @IsIn(['classic', 'survival', 'extreme', 'daily'])
  mode_id!: string;
  @IsIn(['1000', '2000', '3000', '4000', '5000'])
  duration_ms!: string;
  @IsOptional() @IsString() @Length(0, 32)
  category_id?: string;
  @IsOptional() @IsString() @Length(0, 80)
  challenge_id?: string;
  @IsOptional() @IsIn(['1'])
  ruleset_version?: string;
  @IsOptional() @IsIn(['1.0'])
  client_version?: string;
  @IsOptional() @IsIn(['one_handed'])
  capability_partition?: string;
  @IsOptional() @IsIn(['standard'])
  assistance_partition?: string;
  @IsOptional() @IsIn(SCOPES)
  scope?: string;
  @IsOptional() @IsIn(ALL_TIMES)
  period?: string;
  @IsOptional() @Matches(/^[a-f0-9-]{36}$/i)
  season_id?: string;
  @IsOptional() @Matches(/^[A-Z]{2}$/)
  country?: string;
  @IsOptional() @Matches(/^[a-zA-Z0-9_-]{1,128}$/)
  cursor?: string;
}

interface Entry { public_code: string; display_name: string; avatar_id: string; score: number; rank: number; position: number }
type View = 'page' | 'self' | 'near';

@Injectable()
export class LeaderboardService {
  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  async board(playerId: string, query: LeaderboardQuery, view: View = 'page') {
    const scope = query.scope ?? 'global';
    this.config.require(scope === 'country' ? 'FEATURE_COUNTRY_LEADERBOARDS'
      : scope === 'friends' ? 'FEATURE_FRIENDS' : 'FEATURE_GLOBAL_LEADERBOARDS');
    const cfg = {
      ...query, duration_ms: Number(query.duration_ms), ruleset_version: Number(query.ruleset_version ?? '1'),
      client_version: query.client_version ?? '1.0', capability_partition: query.capability_partition ?? 'one_handed',
      assistance_partition: query.assistance_partition ?? 'standard',
    };
    if (!supports(cfg)) throw new BadRequestException('UNSUPPORTED_RULESET');
    const from = await this.timeWindow(query);
    const player = await this.db.player.findUnique({ where: { id: playerId }, include: { profile: true } });
    const mine = player?.publicCode ?? '';
    const country = query.country ?? player?.profile?.country ?? '';
    const scopeFilter = scope === 'country' ? Prisma.sql`AND p."country" = ${country}`
      : scope === 'friends' ? Prisma.sql`AND (s."playerId" = ${playerId}::uuid OR EXISTS (
        SELECT 1 FROM "Friendship" f WHERE
          (f."lowId" = ${playerId}::uuid AND f."highId" = s."playerId") OR
          (f."highId" = ${playerId}::uuid AND f."lowId" = s."playerId")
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
    const entries = await this.db.$queryRaw<Entry[]>(Prisma.sql`
      WITH best AS (
        SELECT u."publicCode" public_code, COALESCE(p."displayName", '') display_name,
          COALESCE(p."avatarId", 'avatar_default') avatar_id, MAX(s."score") score
        FROM "CompetitiveScore" s
        JOIN "Player" u ON u."id" = s."playerId"
        LEFT JOIN "PlayerProfile" p ON p."playerId" = s."playerId"
        WHERE u."deletingAt" IS NULL AND s."partition" = ${partition(cfg)}
          AND s."acceptedAt" >= ${from.start} AND s."acceptedAt" < ${from.end}
          AND (COALESCE(p."publicProfile", false) OR s."playerId" = ${playerId}::uuid)
          AND NOT EXISTS (SELECT 1 FROM "PlayerBlock" b WHERE
            (b."blockerId" = ${playerId}::uuid AND b."blockedId" = s."playerId") OR
            (b."blockedId" = ${playerId}::uuid AND b."blockerId" = s."playerId"))
          ${scopeFilter}
        GROUP BY u."publicCode", p."displayName", p."avatarId"
      ), ranked AS (
        SELECT *, (RANK() OVER (ORDER BY score DESC))::integer rank,
          (ROW_NUMBER() OVER (ORDER BY score DESC, public_code))::integer position FROM best
      )
      SELECT * FROM ranked WHERE ${window}
      ORDER BY score DESC, public_code LIMIT 101
    `);
    const last = entries[Math.min(100, entries.length) - 1];
    return { entries: entries.slice(0, 100),
      next_cursor: view === 'page' && entries.length > 100 && last
        ? Buffer.from(JSON.stringify([last.score, last.public_code])).toString('base64url') : null };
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
    return { challenge_id: `ranked-weekly:${startsAt.toISOString().slice(0, 10)}:v1`,
      starts_at: startsAt, ends_at: endsAt, competitive: true, objectives: [
        { id: 'verified_rounds', target: 50, progress: runs._sum.score ?? 0 },
        { id: 'verified_runs', target: 10, progress: runs._count },
        { id: 'daily_completions', target: 5, progress: completions },
      ],
    };
  }

  private parseCursor(cursor: string) {
    try {
      const [score, code]: unknown[] = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
      if (typeof score === 'number' && Number.isSafeInteger(score) && score >= 0 && score <= 2048
        && typeof code === 'string' && /^[a-z0-9-]{1,32}$/i.test(code)) return { score, code };
    } catch { /* malformed cursors share the same public error */ }
    throw new BadRequestException('INVALID_CURSOR');
  }

  private async timeWindow(query: LeaderboardQuery) {
    const now = new Date();
    const midnight = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
    const end = new Date('9999-12-31T23:59:59.999Z');
    if (query.period === 'daily') return { start: midnight, end };
    if (query.period === 'weekly') return { start: new Date(midnight.getTime() - (midnight.getUTCDay() + 6) % 7 * 86_400_000), end };
    if (query.period === 'monthly') return { start: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)), end };
    if (query.period === 'seasonal') {
      this.config.require('FEATURE_SEASONS');
      const season = await this.db.competitiveSeason.findFirst({ where: query.season_id
        ? { id: query.season_id } : { startsAt: { lte: now }, endsAt: { gt: now } } });
      if (!season) throw new BadRequestException('UNKNOWN_SEASON');
      return { start: season.startsAt, end: season.endsAt };
    }
    return { start: new Date(0), end };
  }
}

@Controller('leaderboards')
@UseGuards(AuthGuard)
export class LeaderboardController {
  constructor(private readonly service: LeaderboardService) {}

  @Get()
  list(@CurrentPlayer() player: AuthenticatedPlayer, @Query() query: LeaderboardQuery) {
    return this.service.board(player.id, query);
  }

  @Get('me')
  self(@CurrentPlayer() player: AuthenticatedPlayer, @Query() query: LeaderboardQuery) {
    return this.service.board(player.id, query, 'self');
  }

  @Get('near-me')
  near(@CurrentPlayer() player: AuthenticatedPlayer, @Query() query: LeaderboardQuery) {
    return this.service.board(player.id, query, 'near');
  }
}

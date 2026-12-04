import { BadRequestException, Controller, Get, Param, Post, Query, UseGuards } from '@nestjs/common';
import { IsIn, IsOptional } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { Config } from '../config/config';
import { PrismaService } from '../common/prisma.service';
import { DAILY_SESSION_DURATION_MS } from '../competitive-runs/rules';
import { LeaderboardQuery } from '../leaderboards/leaderboards.dto';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { DailyChallengeService } from './daily.service';

class DailyQuery {
  @IsOptional() @IsIn(['1000', '2000', '3000', '4000', '5000'])
  duration_ms?: string;
}

@Controller('challenges')
@UseGuards(AuthGuard)
export class ChallengesController {
  constructor(
    private readonly flags: Config,
    private readonly boards: LeaderboardService,
    private readonly daily: DailyChallengeService,
  ) {}

  @Get('daily')
  today(@Query() query: DailyQuery) {
    this.flags.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    const duration = Number(query.duration_ms ?? String(DAILY_SESSION_DURATION_MS));
    if (duration !== DAILY_SESSION_DURATION_MS) {
      throw new BadRequestException('UNSUPPORTED_DURATION');
    }
    return this.daily.ensureToday();
  }

  @Get('daily/me')
  me(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.daily.me(player.id);
  }

  @Get('daily/history')
  history(@CurrentPlayer() player: AuthenticatedPlayer, @Query('cursor') cursor?: string) {
    return this.daily.history(player.id, cursor);
  }

  @Get('weekly')
  weekly(@CurrentPlayer() player: AuthenticatedPlayer) {
    this.flags.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    return this.boards.weeklyObjectives(player.id);
  }

  @Get('daily/:id/leaderboard')
  dailyLeaderboard(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Param('id') id: string,
    @Query() query: LeaderboardQuery,
  ) {
    return this.leaderboard(player, id, query);
  }

  @Get(':id/leaderboard')
  leaderboard(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Param('id') id: string,
    @Query() query: LeaderboardQuery,
  ) {
    const manifest = this.daily.byChallengeId(id);
    return Promise.resolve(manifest).then((resolved) => {
      if (Number(query.duration_ms ?? DAILY_SESSION_DURATION_MS) !== resolved.duration_ms
        || (query.mode_id ?? 'daily') !== 'daily') {
        throw new BadRequestException('PARTITION_MISMATCH');
      }
      return this.boards.board(player.id, {
        ...query,
        mode_id: 'daily',
        duration_ms: String(resolved.duration_ms),
        challenge_id: id,
        ruleset_version: String(resolved.ruleset_version),
      });
    });
  }

  @Get(':id')
  byId(@Param('id') id: string) {
    return this.daily.byChallengeId(id);
  }
}

@Controller('seasons')
@UseGuards(AuthGuard)
export class SeasonsController {
  constructor(private readonly flags: Config, private readonly database: PrismaService) {}

  @Get()
  list() {
    this.flags.require('FEATURE_SEASONS');
    return this.database.competitiveSeason.findMany({ orderBy: { startsAt: 'desc' }, take: 100 });
  }

  @Get('current')
  current() {
    this.flags.require('FEATURE_SEASONS');
    const now = new Date();
    return this.database.competitiveSeason.findFirst({
      where: { startsAt: { lte: now }, endsAt: { gt: now } }, orderBy: { startsAt: 'desc' },
    });
  }

  @Post(':id/finalize')
  finalize(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.flags.require('FEATURE_SEASONS');
    if (!player.admin) throw new ApiError(403, 'FORBIDDEN', 'This action needs a season administrator.');
    this.validateUuid(id);
    return this.database.$transaction(async (db) => {
      const season = await db.competitiveSeason.findUnique({ where: { id } });
      if (!season) throw new ApiError(404, 'UNKNOWN_SEASON', 'The requested season was not found.');
      if (season.status === 'COMPLETED') return { status: 'COMPLETED' };
      if (season.endsAt > new Date()) throw new ApiError(409, 'SEASON_OPEN', 'The season is still active.');
      const updated = await db.competitiveSeason.updateMany({
        where: { id, status: { not: 'COMPLETED' } }, data: { status: 'FINALIZING' },
      });
      if (!updated.count) return { status: 'COMPLETED' };
      const entitlement = `badge_season_${season.id}`;
      await db.$executeRaw`
        INSERT INTO "SeasonReward" ("seasonId", "playerId", "entitlementId")
        SELECT ${id}::uuid, scores."playerId", ${entitlement}
        FROM "CompetitiveScore" scores JOIN "Player" players ON players."id" = scores."playerId"
        JOIN "CompetitiveRun" runs ON runs."id" = scores."runId"
        WHERE scores."acceptedAt" >= ${season.startsAt} AND scores."acceptedAt" < ${season.endsAt}
          AND players."deletingAt" IS NULL AND (runs."config"->>'ruleset_version') = ${String(season.rulesetVersion)}
        GROUP BY scores."playerId"
        ON CONFLICT ("seasonId", "playerId") DO NOTHING
      `;
      await db.competitiveSeason.update({ where: { id }, data: { status: 'COMPLETED' } });
      return { status: 'COMPLETED' };
    });
  }

  @Post(':id/claim')
  claim(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.flags.require('FEATURE_SEASONS');
    this.validateUuid(id);
    return this.database.$transaction(async (db) => {
      const reward = await db.seasonReward.findUnique({ where: { seasonId_playerId: { seasonId: id, playerId: player.id } } });
      if (!reward) throw new ApiError(404, 'NO_SEASON_REWARD', 'No season reward is available.');
      await db.seasonReward.updateMany({
        where: { seasonId: id, playerId: player.id, claimedAt: null }, data: { claimedAt: new Date() },
      });
      await db.playerEntitlement.createMany({
        data: { playerId: player.id, entitlementId: reward.entitlementId }, skipDuplicates: true,
      });
      return { claimed: true, entitlement_id: reward.entitlementId };
    });
  }

  private validateUuid(id: string) {
    if (!/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(id)) {
      throw new ApiError(404, 'UNKNOWN_SEASON', 'The requested season was not found.');
    }
  }
}

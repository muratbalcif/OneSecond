import { BadRequestException, Controller, Get, NotFoundException, Param, Post, Query, UseGuards } from '@nestjs/common';
import { IsIn, IsOptional } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { Config } from '../config/config';
import { PrismaService } from '../common/prisma.service';
import { dailyId, dailySeed, roundManifest } from '../competitive-runs/rules';
import { LeaderboardQuery } from '../leaderboards/leaderboards.dto';
import { LeaderboardService } from '../leaderboards/leaderboards.service';

class DailyQuery {
  @IsOptional() @IsIn(['1000', '2000', '3000', '4000', '5000'])
  duration_ms?: string;
}

@Controller('challenges')
@UseGuards(AuthGuard)
export class ChallengesController {
  constructor(private readonly flags: Config, private readonly boards: LeaderboardService) {}

  @Get('daily')
  daily(@Query() query: DailyQuery) {
    this.flags.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    return this.manifest(new Date(), Number(query.duration_ms ?? '1000'));
  }

  @Get('weekly')
  weekly(@CurrentPlayer() player: AuthenticatedPlayer) {
    this.flags.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    return this.boards.weeklyObjectives(player.id);
  }

  @Get(':id')
  byId(@Param('id') id: string) {
    this.flags.require('FEATURE_ONLINE_DAILY_CHALLENGES');
    const pieces = id.split(':');
    const utc = pieces[1] ?? '';
    const duration = pieces[3] ?? '';
    if (pieces.length !== 5 || !/^\d{4}-\d{2}-\d{2}$/.test(utc) || !/^[1-5]000$/.test(duration)) {
      throw new NotFoundException('CHALLENGE_NOT_FOUND');
    }
    const date = new Date(utc + 'T00:00:00Z');
    if (Number.isNaN(date.getTime()) || date > new Date() || dailyId(date, Number(duration)) !== id) {
      throw new NotFoundException('CHALLENGE_NOT_FOUND');
    }
    return this.manifest(date, Number(duration));
  }

  @Get(':id/leaderboard')
  leaderboard(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string, @Query() query: LeaderboardQuery) {
    const manifest = this.byId(id);
    if (Number(query.duration_ms) !== manifest.duration_ms || query.mode_id !== 'daily') {
      throw new BadRequestException('PARTITION_MISMATCH');
    }
    return this.boards.board(player.id, { ...query, challenge_id: id });
  }

  private manifest(now: Date, duration: number) {
    const id = dailyId(now, duration);
    const seed = dailySeed(id);
    const starts = new Date(now.toISOString().slice(0, 10) + 'T00:00:00Z');
    return { challenge_id: id, utc_date: starts.toISOString().slice(0, 10), ruleset_version: 1, generator_version: 1,
      duration_ms: duration, capability_partition: 'one_handed', seed,
      starts_at: starts, ends_at: new Date(starts.getTime() + 86_400_000),
      rounds: Array.from({ length: 10 }, (_, i) => roundManifest(seed, i + 1)),
    };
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

import { BadRequestException, Controller, Get, Param, ParseUUIDPipe, Query, UseGuards } from '@nestjs/common';
import { IsIn, IsOptional } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { Config } from '../config/config';
import { DAILY_SESSION_DURATION_MS } from '../competitive-runs/rules';
import { LeaderboardQuery } from '../leaderboards/leaderboards.dto';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { ManagedChallengeService } from './managed.service';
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
    private readonly managed: ManagedChallengeService,
  ) {}

  @Get('managed')
  activeManaged(@Query('cursor',new ParseUUIDPipe({optional:true})) cursor?: string) {
    return this.managed.publicList(cursor);
  }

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

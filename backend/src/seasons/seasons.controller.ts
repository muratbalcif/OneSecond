import {
  Body, Controller, Get, Param, Post, Query, UseGuards,
} from '@nestjs/common';
import { IsIn, IsInt, IsObject, IsOptional, IsString, Max, Min } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { SeasonsService } from './seasons.service';

class CreateSeasonDto {
  @IsOptional() @IsInt() @Min(1) @Max(9999) season_number?: number;
  @IsOptional() @IsString() code?: string;
  @IsOptional() @IsString() title_key?: string;
  @IsOptional() @IsString() description_key?: string;
  @IsOptional() @IsString() name_key?: string;
  @IsOptional() @IsString() starts_at?: string;
  @IsOptional() @IsString() ends_at?: string;
  @IsOptional() @IsObject() theme?: Record<string, unknown>;
}

class ScheduleSeasonDto {
  @IsOptional() @IsString() starts_at?: string;
  @IsOptional() @IsString() ends_at?: string;
}

class LeaderboardQuery {
  @IsOptional() @IsIn(['global', 'country', 'friends']) scope?: string;
  @IsOptional() @IsString() country?: string;
  @IsOptional() @IsString() cursor?: string;
  @IsOptional() @IsIn(['page', 'self', 'near']) view?: string;
}

@Controller('seasons')
@UseGuards(AuthGuard)
export class SeasonsController {
  constructor(private readonly seasons: SeasonsService) {}

  @Get()
  list() {
    return this.seasons.list();
  }

  @Get('current')
  current() {
    return this.seasons.current();
  }

  @Get('me/history')
  history(@CurrentPlayer() player: AuthenticatedPlayer, @Query('cursor') cursor?: string) {
    return this.seasons.history(player.id, cursor);
  }

  @Get('me/rewards')
  rewards(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.seasons.myRewards(player.id);
  }

  @Get(':id/me')
  me(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.seasons.me(player.id, id);
  }

  @Get(':id/leaderboard')
  leaderboard(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Param('id') id: string,
    @Query() query: LeaderboardQuery,
  ) {
    return this.seasons.leaderboard(player.id, id, query);
  }

  @Get(':id/status')
  status(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.requireAdmin(player);
    return this.seasons.status(id);
  }

  @Get(':id')
  byId(@Param('id') id: string) {
    return this.seasons.byId(id);
  }

  @Post()
  create(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: CreateSeasonDto) {
    this.requireAdmin(player);
    return this.seasons.create(player.id, body);
  }

  @Post(':id/schedule')
  schedule(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Param('id') id: string,
    @Body() body: ScheduleSeasonDto,
  ) {
    this.requireAdmin(player);
    return this.seasons.schedule(player.id, id, body.starts_at, body.ends_at);
  }

  @Post(':id/activate')
  activate(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.requireAdmin(player);
    return this.seasons.activate(id, { adminId: player.id });
  }

  @Post(':id/finalize')
  finalize(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.requireAdmin(player);
    return this.seasons.beginFinalization(id, { adminId: player.id });
  }

  @Post(':id/rewards/retry')
  retryRewards(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.requireAdmin(player);
    return this.seasons.retryFailedRewards(player.id, id);
  }

  @Post(':id/archive')
  archive(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.requireAdmin(player);
    return this.seasons.archive(player.id, id);
  }

  @Post(':id/rewards/acknowledge')
  acknowledge(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.seasons.acknowledge(player.id, id);
  }

  /** Legacy claim alias → acknowledge (no second wallet grant). */
  @Post(':id/claim')
  claim(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.seasons.acknowledge(player.id, id);
  }

  private requireAdmin(player: AuthenticatedPlayer) {
    if (!player.admin) throw new ApiError(403, 'FORBIDDEN', 'This action needs a season administrator.');
  }
}

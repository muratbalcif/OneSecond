import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { LeaderboardQuery } from './leaderboards.dto';
import { LeaderboardService } from './leaderboards.service';

export { LeaderboardQuery } from './leaderboards.dto';
export { LeaderboardService } from './leaderboards.service';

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

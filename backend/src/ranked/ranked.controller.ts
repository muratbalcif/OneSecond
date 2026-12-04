import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { IsOptional, Matches } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { RankedRatingService } from './rating.service';

class HistoryQuery {
  @IsOptional() @Matches(/^\d{4}-\d{2}-\d{2}T/)
  cursor?: string;
}

@Controller('ranked')
@UseGuards(AuthGuard)
export class RankedController {
  constructor(private readonly ratings: RankedRatingService) {}

  @Get('me')
  me(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.ratings.profile(player.id);
  }

  @Get('history')
  history(@CurrentPlayer() player: AuthenticatedPlayer, @Query() query: HistoryQuery) {
    return this.ratings.history(player.id, query.cursor);
  }

  @Get('leagues')
  leagues() {
    return this.ratings.leagues();
  }

  @Get('ruleset')
  ruleset() {
    return this.ratings.ruleset();
  }
}

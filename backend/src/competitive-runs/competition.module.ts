import { Module } from '@nestjs/common';
import { ChallengesController, SeasonsController } from '../challenges/challenges.controller';
import { LeaderboardController } from '../leaderboards/leaderboards.controller';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { RankedController } from '../ranked/ranked.controller';
import { RankedRatingService } from '../ranked/rating.service';
import { CompetitionController } from './competition.controller';
import { CompetitionService } from './competition.service';

@Module({
  controllers: [
    CompetitionController, LeaderboardController, ChallengesController, SeasonsController, RankedController,
  ],
  providers: [CompetitionService, LeaderboardService, RankedRatingService],
  exports: [CompetitionService, LeaderboardService, RankedRatingService],
})
export class CompetitionModule {}

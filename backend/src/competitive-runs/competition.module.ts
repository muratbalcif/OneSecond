import { Module } from '@nestjs/common';
import { ChallengesController, SeasonsController } from '../challenges/challenges.controller';
import { LeaderboardController, LeaderboardService } from '../leaderboards/leaderboards.controller';
import { CompetitionController } from './competition.controller';
import { CompetitionService } from './competition.service';

@Module({
  controllers: [CompetitionController, LeaderboardController, ChallengesController, SeasonsController],
  providers: [CompetitionService, LeaderboardService],
  exports: [CompetitionService],
})
export class CompetitionModule {}

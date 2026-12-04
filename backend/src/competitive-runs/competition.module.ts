import { Module } from '@nestjs/common';
import { ChallengesController, SeasonsController } from '../challenges/challenges.controller';
import { LeaderboardController } from '../leaderboards/leaderboards.controller';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { CompetitionController } from './competition.controller';
import { CompetitionService } from './competition.service';

@Module({
  controllers: [CompetitionController, LeaderboardController, ChallengesController, SeasonsController],
  providers: [CompetitionService, LeaderboardService],
  exports: [CompetitionService, LeaderboardService],
})
export class CompetitionModule {}

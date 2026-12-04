import { Module, forwardRef } from '@nestjs/common';
import { ChallengesController, SeasonsController } from '../challenges/challenges.controller';
import { DailyChallengeService } from '../challenges/daily.service';
import { LeaderboardController } from '../leaderboards/leaderboards.controller';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { RankedController } from '../ranked/ranked.controller';
import { RankedRatingService } from '../ranked/rating.service';
import { SocialModule } from '../social/social.module';
import { CompetitionController } from './competition.controller';
import { CompetitionService } from './competition.service';

@Module({
  imports: [forwardRef(() => SocialModule)],
  controllers: [
    CompetitionController, LeaderboardController, ChallengesController, SeasonsController, RankedController,
  ],
  providers: [CompetitionService, LeaderboardService, RankedRatingService, DailyChallengeService],
  exports: [CompetitionService, LeaderboardService, RankedRatingService, DailyChallengeService],
})
export class CompetitionModule {}

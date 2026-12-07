import { Module, OnModuleDestroy, OnModuleInit, forwardRef } from '@nestjs/common';
import { ChallengesController } from '../challenges/challenges.controller';
import { ManagedChallengeService } from '../challenges/managed.service';
import { DailyChallengeService } from '../challenges/daily.service';
import { LeaderboardController } from '../leaderboards/leaderboards.controller';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { RankedController } from '../ranked/ranked.controller';
import { RankedRatingService } from '../ranked/rating.service';
import { SeasonsController } from '../seasons/seasons.controller';
import { SeasonsService } from '../seasons/seasons.service';
import { SocialModule } from '../social/social.module';
import { CompetitionController } from './competition.controller';
import { CompetitionService } from './competition.service';
import { BotsModule } from '../bots/bots.module';

@Module({
  imports: [forwardRef(() => SocialModule), BotsModule],
  controllers: [
    CompetitionController, LeaderboardController, ChallengesController, SeasonsController, RankedController,
  ],
  providers: [
    CompetitionService, LeaderboardService, RankedRatingService, DailyChallengeService, SeasonsService, ManagedChallengeService,
  ],
  exports: [
    CompetitionService, LeaderboardService, RankedRatingService, DailyChallengeService, SeasonsService, ManagedChallengeService,
  ],
})
export class CompetitionModule implements OnModuleInit, OnModuleDestroy {
  private timer?: ReturnType<typeof setInterval>;
  private running?: Promise<void>;

  constructor(private readonly seasons: SeasonsService, private readonly managed: ManagedChallengeService) {}

  onModuleInit(): void {
    this.timer = setInterval(() => {
      if (this.running) return;
      this.running = Promise.allSettled([this.seasons.reconcile(),this.managed.reconcile()])
        .then(() => undefined)
        .finally(() => { this.running = undefined; });
    }, 30_000);
    this.timer.unref();
  }

  async onModuleDestroy(): Promise<void> {
    if (this.timer) clearInterval(this.timer);
    await this.running;
  }
}

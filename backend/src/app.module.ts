import { Module } from '@nestjs/common';
import { AnalyticsModule } from './analytics/analytics.module';
import { AuthModule } from './auth/auth.module';
import { CloudSyncModule } from './cloud-sync/cloud-sync.module';
import { CommonModule } from './common/common.module';
import { CompetitionModule } from './competitive-runs/competition.module';
import { HealthModule } from './health/health.module';
import { ModerationModule } from './moderation/moderation.module';
import { PlayersModule } from './players/players.module';
import { SocialModule } from './social/social.module';
import { EconomyModule } from './economy/economy.module';
import { MonetizationModule } from './monetization/monetization.module';
import { NotificationsModule } from './notifications/notifications.module';
import { BotsModule } from './bots/bots.module';
import { MatchmakingModule } from './matchmaking/matchmaking.module';
import { AdminModule } from './admin/admin.module';
import { ReferralsModule } from './referrals/referrals.module';

@Module({
  imports: [
    CommonModule, AuthModule, PlayersModule, ModerationModule, HealthModule,
    CompetitionModule, SocialModule, CloudSyncModule, EconomyModule, MonetizationModule, ReferralsModule,
    NotificationsModule, BotsModule, MatchmakingModule, AdminModule, AnalyticsModule,
  ],
})
export class AppModule {}


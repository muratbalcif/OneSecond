import { Module } from '@nestjs/common';
import { AnalyticsModule } from '../analytics/analytics.module';
import { AdminAnalyticsController } from './admin-analytics.controller';
import { BotsModule } from '../bots/bots.module';
import { CompetitionModule } from '../competitive-runs/competition.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { AdminLiveOpsController } from './admin-liveops.controller';
import { SupportModule } from '../support/support.module';
import { AdminSupportController } from './admin-support.controller';
import { AdminAuditService } from './admin-audit.service';
import { AdminCompetitionService } from './admin-competition.service';
import { AdminDashboardService } from './admin-dashboard.service';
import { AdminOpsService } from './admin-ops.service';
import { AdminPlayersService } from './admin-players.service';
import {
  AdminCompetitionController, AdminCoreController, AdminLiveConfigController, AdminOpsController, AdminPlayersController,
  AdminSeasonsController,
} from './admin.controller';
import { AdminGuard, AdminMaintenance } from './admin.guard';
import { AdminIdempotencyInterceptor } from './idempotency.interceptor';

/** OS-43A: server-to-server administrative API for the MZG Studio gateway (FEATURE_ADMIN_API, HMAC + RBAC). */
@Module({
  imports: [CompetitionModule, BotsModule, NotificationsModule, AnalyticsModule, SupportModule],
  controllers: [
    AdminCoreController, AdminPlayersController, AdminSeasonsController, AdminCompetitionController, AdminLiveConfigController,
    AdminOpsController, AdminLiveOpsController, AdminAnalyticsController, AdminSupportController,
  ],
  providers: [
    AdminAuditService, AdminGuard, AdminIdempotencyInterceptor, AdminMaintenance, AdminPlayersService, AdminDashboardService,
    AdminCompetitionService, AdminOpsService,
  ],
})
export class AdminModule {}

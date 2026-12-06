import { Module } from '@nestjs/common';
import { CampaignService } from './campaign.service';
import { EngagementService } from './engagement.service';
import { InboxService } from './inbox.service';
import { NotificationAdminController, PushController } from './push.controller';
import { PushService } from './push.service';

@Module({
  controllers: [PushController, NotificationAdminController],
  providers: [PushService, InboxService, EngagementService, CampaignService],
  exports: [PushService, EngagementService, CampaignService],
})
export class NotificationsModule {}

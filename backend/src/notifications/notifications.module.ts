import { Module } from '@nestjs/common';
import { CampaignService } from './campaign.service';
import { EngagementService } from './engagement.service';
import { InboxService } from './inbox.service';
import { PushController } from './push.controller';
import { PushService } from './push.service';

@Module({
  controllers: [PushController],
  providers: [PushService, InboxService, EngagementService, CampaignService],
  exports: [PushService, EngagementService, CampaignService],
})
export class NotificationsModule {}

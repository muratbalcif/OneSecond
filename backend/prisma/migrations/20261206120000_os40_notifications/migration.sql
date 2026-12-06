-- OS-40: push notifications, inbox, retention. Additive only: no drops, no data rewrites.

ALTER TABLE "PlayerDevice"
  ADD COLUMN IF NOT EXISTS "buildNumber" VARCHAR(16),
  ADD COLUMN IF NOT EXISTS "locale" VARCHAR(16),
  ADD COLUMN IF NOT EXISTS "timezone" VARCHAR(64),
  ADD COLUMN IF NOT EXISTS "permission" VARCHAR(16) NOT NULL DEFAULT 'unknown',
  ADD COLUMN IF NOT EXISTS "tokenUpdatedAt" TIMESTAMP(3);
CREATE INDEX IF NOT EXISTS "PlayerDevice_deviceId_idx" ON "PlayerDevice"("deviceId");

ALTER TABLE "SocialNotification"
  ADD COLUMN IF NOT EXISTS "category" VARCHAR(16) NOT NULL DEFAULT 'social',
  ADD COLUMN IF NOT EXISTS "destination" VARCHAR(32),
  ADD COLUMN IF NOT EXISTS "entityId" VARCHAR(64),
  ADD COLUMN IF NOT EXISTS "openedAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "deletedAt" TIMESTAMP(3);
CREATE INDEX IF NOT EXISTS "SocialNotification_playerId_deletedAt_readAt_idx"
  ON "SocialNotification"("playerId", "deletedAt", "readAt");
-- Backfill categories for existing inbox rows (metadata only).
UPDATE "SocialNotification" SET "category" = 'duels' WHERE "kind" LIKE 'DUEL_%' AND "category" = 'social';
UPDATE "SocialNotification" SET "category" = 'seasons' WHERE "kind" LIKE 'SEASON_%' AND "category" = 'social';

ALTER TABLE "PushOutbox"
  ADD COLUMN IF NOT EXISTS "category" VARCHAR(16) NOT NULL DEFAULT 'social',
  ADD COLUMN IF NOT EXISTS "engagement" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "notificationId" UUID,
  ADD COLUMN IF NOT EXISTS "campaignId" UUID,
  ADD COLUMN IF NOT EXISTS "lockedBy" VARCHAR(64),
  ADD COLUMN IF NOT EXISTS "lockedUntil" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "sentAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "expiresAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "templateVersion" INTEGER NOT NULL DEFAULT 1;
CREATE INDEX IF NOT EXISTS "PushOutbox_playerId_engagement_sentAt_idx"
  ON "PushOutbox"("playerId", "engagement", "sentAt");
CREATE INDEX IF NOT EXISTS "PushOutbox_campaignId_idx" ON "PushOutbox"("campaignId");

CREATE TABLE IF NOT EXISTS "NotificationCampaign" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "name" VARCHAR(80) NOT NULL,
  "status" VARCHAR(16) NOT NULL DEFAULT 'DRAFT',
  "category" VARCHAR(16) NOT NULL DEFAULT 'announcements',
  "titleEn" VARCHAR(80) NOT NULL,
  "bodyEn" VARCHAR(240) NOT NULL,
  "titleTr" VARCHAR(80) NOT NULL,
  "bodyTr" VARCHAR(240) NOT NULL,
  "destination" VARCHAR(32) NOT NULL DEFAULT 'HOME',
  "audience" JSONB NOT NULL DEFAULT '{}',
  "scheduledAt" TIMESTAMP(3),
  "createdBy" VARCHAR(64),
  "activatedAt" TIMESTAMP(3),
  "completedAt" TIMESTAMP(3),
  "cursor" UUID,
  "enqueued" INTEGER NOT NULL DEFAULT 0,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "NotificationCampaign_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "NotificationCampaign_status_scheduledAt_idx"
  ON "NotificationCampaign"("status", "scheduledAt");

CREATE TABLE IF NOT EXISTS "NotificationDeliveryEvent" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "outboxId" UUID,
  "playerId" UUID NOT NULL,
  "kind" VARCHAR(32) NOT NULL,
  "event" VARCHAR(24) NOT NULL,
  "errorCode" VARCHAR(48),
  "devices" INTEGER NOT NULL DEFAULT 0,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "NotificationDeliveryEvent_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "NotificationDeliveryEvent_playerId_fkey" FOREIGN KEY ("playerId")
    REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE INDEX IF NOT EXISTS "NotificationDeliveryEvent_createdAt_idx" ON "NotificationDeliveryEvent"("createdAt");
CREATE INDEX IF NOT EXISTS "NotificationDeliveryEvent_playerId_createdAt_idx"
  ON "NotificationDeliveryEvent"("playerId", "createdAt" DESC);

CREATE TABLE IF NOT EXISTS "PlayerEngagementState" (
  "playerId" UUID NOT NULL,
  "lastActiveAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "timezone" VARCHAR(64) NOT NULL DEFAULT 'UTC',
  "locale" VARCHAR(8) NOT NULL DEFAULT 'en',
  "retentionStage" INTEGER NOT NULL DEFAULT 0,
  "retentionStageAt" TIMESTAMP(3),
  "lastScheduledDate" CHAR(10),
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "PlayerEngagementState_pkey" PRIMARY KEY ("playerId"),
  CONSTRAINT "PlayerEngagementState_playerId_fkey" FOREIGN KEY ("playerId")
    REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE INDEX IF NOT EXISTS "PlayerEngagementState_lastActiveAt_idx" ON "PlayerEngagementState"("lastActiveAt");

-- OS-22 Friends privacy + in-app social notifications (additive).

ALTER TABLE "PlayerProfile"
  ADD COLUMN IF NOT EXISTS "showOnlineStatus" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS "showCountry" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS "showPublicStats" BOOLEAN NOT NULL DEFAULT true;

CREATE TABLE "SocialNotification" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "playerId" UUID NOT NULL,
  "kind" VARCHAR(32) NOT NULL,
  "dedupeKey" VARCHAR(96) NOT NULL,
  "payload" JSONB NOT NULL DEFAULT '{}',
  "readAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "SocialNotification_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "SocialNotification_playerId_createdAt_idx"
  ON "SocialNotification"("playerId", "createdAt" DESC);

CREATE UNIQUE INDEX "SocialNotification_playerId_kind_dedupeKey_key"
  ON "SocialNotification"("playerId", "kind", "dedupeKey");

ALTER TABLE "SocialNotification"
  ADD CONSTRAINT "SocialNotification_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "PlayerReport"
  ADD COLUMN IF NOT EXISTS "reviewStatus" VARCHAR(16) NOT NULL DEFAULT 'PENDING';

CREATE INDEX IF NOT EXISTS "PlayerReport_reporterId_targetId_category_idx"
  ON "PlayerReport"("reporterId", "targetId", "category");

-- OS-25: push device tokens, notification outbox, leaderboard/season indexes.

ALTER TABLE "PlayerDevice"
  ADD COLUMN IF NOT EXISTS "platform" VARCHAR(16) NOT NULL DEFAULT 'unknown',
  ADD COLUMN IF NOT EXISTS "pushToken" VARCHAR(512),
  ADD COLUMN IF NOT EXISTS "pushEnabled" BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS "appVersion" VARCHAR(32),
  ADD COLUMN IF NOT EXISTS "lastSeenAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE UNIQUE INDEX IF NOT EXISTS "PlayerDevice_pushToken_key"
  ON "PlayerDevice"("pushToken") WHERE "pushToken" IS NOT NULL;
CREATE INDEX IF NOT EXISTS "PlayerDevice_playerId_pushEnabled_idx"
  ON "PlayerDevice"("playerId", "pushEnabled");

CREATE TABLE IF NOT EXISTS "PushOutbox" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "playerId" UUID NOT NULL,
  "kind" VARCHAR(32) NOT NULL,
  "dedupeKey" VARCHAR(96) NOT NULL,
  "payload" JSONB NOT NULL DEFAULT '{}',
  "status" VARCHAR(16) NOT NULL DEFAULT 'PENDING',
  "attempts" INTEGER NOT NULL DEFAULT 0,
  "availableAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "lastError" VARCHAR(160),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "PushOutbox_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "PushOutbox_playerId_kind_dedupeKey_key"
  ON "PushOutbox"("playerId", "kind", "dedupeKey");
CREATE INDEX IF NOT EXISTS "PushOutbox_status_availableAt_idx"
  ON "PushOutbox"("status", "availableAt");

ALTER TABLE "PushOutbox"
  ADD CONSTRAINT "PushOutbox_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Performance indexes for friends / seasons / ranked history.
CREATE INDEX IF NOT EXISTS "Friendship_lowId_idx" ON "Friendship"("lowId");
CREATE INDEX IF NOT EXISTS "Friendship_highId_idx" ON "Friendship"("highId");
CREATE INDEX IF NOT EXISTS "SeasonPlayerRating_seasonId_finalRating_idx"
  ON "SeasonPlayerRating"("seasonId", "finalRating" DESC NULLS LAST);
CREATE INDEX IF NOT EXISTS "RankedRatingEvent_playerId_seasonId_createdAt_idx"
  ON "RankedRatingEvent"("playerId", "seasonId", "createdAt" DESC);

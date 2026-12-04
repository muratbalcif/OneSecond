-- BOT-01: dynamic AI player system (separate from authenticated Player rows).

CREATE TABLE "BotPlayer" (
    "id" UUID NOT NULL,
    "publicCode" VARCHAR(16) NOT NULL,
    "username" VARCHAR(24) NOT NULL,
    "avatarId" VARCHAR(64) NOT NULL DEFAULT 'avatar_default',
    "regionCode" CHAR(2) NOT NULL,
    "isBot" BOOLEAN NOT NULL DEFAULT true,
    "skillLevel" VARCHAR(24) NOT NULL,
    "playStyle" VARCHAR(24) NOT NULL,
    "activityLevel" VARCHAR(24) NOT NULL,
    "preferredGameMode" VARCHAR(24) NOT NULL,
    "scoreMultiplier" DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    "ratingPoints" INTEGER NOT NULL DEFAULT 1000,
    "active" BOOLEAN NOT NULL DEFAULT true,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "lastActivityAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "BotPlayer_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "BotPlayer_rating_nonneg" CHECK ("ratingPoints" >= 0),
    CONSTRAINT "BotPlayer_multiplier_positive" CHECK ("scoreMultiplier" > 0)
);

CREATE UNIQUE INDEX "BotPlayer_publicCode_key" ON "BotPlayer"("publicCode");
CREATE UNIQUE INDEX "BotPlayer_username_key" ON "BotPlayer"("username");
CREATE INDEX "BotPlayer_active_skillLevel_idx" ON "BotPlayer"("active", "skillLevel");
CREATE INDEX "BotPlayer_regionCode_active_idx" ON "BotPlayer"("regionCode", "active");
CREATE INDEX "BotPlayer_active_lastActivityAt_idx" ON "BotPlayer"("active", "lastActivityAt");

CREATE TABLE "BotScore" (
    "id" UUID NOT NULL,
    "botId" UUID NOT NULL,
    "partition" TEXT NOT NULL,
    "periodKind" VARCHAR(16) NOT NULL,
    "periodKey" VARCHAR(32) NOT NULL,
    "score" INTEGER NOT NULL,
    "personalBest" INTEGER NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "BotScore_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "BotScore_score_nonneg" CHECK ("score" >= 0 AND "personalBest" >= 0),
    CONSTRAINT "BotScore_botId_fkey" FOREIGN KEY ("botId") REFERENCES "BotPlayer"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "BotScore_botId_partition_periodKind_periodKey_key"
  ON "BotScore"("botId", "partition", "periodKind", "periodKey");
CREATE INDEX "BotScore_partition_period_score_idx"
  ON "BotScore"("partition", "periodKind", "periodKey", "score" DESC);
CREATE INDEX "BotScore_botId_updatedAt_idx" ON "BotScore"("botId", "updatedAt");

CREATE TABLE "BotActivityLog" (
    "id" UUID NOT NULL,
    "botId" UUID,
    "action" VARCHAR(48) NOT NULL,
    "detail" JSONB NOT NULL DEFAULT '{}',
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "BotActivityLog_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "BotActivityLog_createdAt_idx" ON "BotActivityLog"("createdAt" DESC);
CREATE INDEX "BotActivityLog_botId_createdAt_idx" ON "BotActivityLog"("botId", "createdAt" DESC);

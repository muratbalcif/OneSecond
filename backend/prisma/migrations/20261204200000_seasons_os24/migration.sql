-- OS-24 Competitive seasons: lifecycle metadata, seasonal ratings, rewards, finalization.

ALTER TABLE "CompetitiveSeason"
  ADD COLUMN IF NOT EXISTS "seasonNumber" INTEGER,
  ADD COLUMN IF NOT EXISTS "code" VARCHAR(32),
  ADD COLUMN IF NOT EXISTS "titleKey" VARCHAR(96),
  ADD COLUMN IF NOT EXISTS "descriptionKey" VARCHAR(96),
  ADD COLUMN IF NOT EXISTS "themeConfig" JSONB NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS "resetConfigVersion" INTEGER NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

UPDATE "CompetitiveSeason"
SET "seasonNumber" = COALESCE("seasonNumber", 1),
    "code" = COALESCE("code", 'season_' || LPAD(COALESCE("seasonNumber", 1)::text, 2, '0')),
    "titleKey" = COALESCE("titleKey", "nameKey"),
    "descriptionKey" = COALESCE("descriptionKey", "nameKey" || '_DESC');

ALTER TABLE "CompetitiveSeason"
  ALTER COLUMN "seasonNumber" SET NOT NULL,
  ALTER COLUMN "code" SET NOT NULL,
  ALTER COLUMN "titleKey" SET NOT NULL,
  ALTER COLUMN "descriptionKey" SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS "CompetitiveSeason_seasonNumber_key"
  ON "CompetitiveSeason"("seasonNumber");
CREATE UNIQUE INDEX IF NOT EXISTS "CompetitiveSeason_code_key"
  ON "CompetitiveSeason"("code");
CREATE INDEX IF NOT EXISTS "CompetitiveSeason_status_startsAt_idx"
  ON "CompetitiveSeason"("status", "startsAt");

ALTER TABLE "RankedRatingEvent"
  ADD COLUMN IF NOT EXISTS "seasonId" UUID;

CREATE INDEX IF NOT EXISTS "RankedRatingEvent_seasonId_createdAt_idx"
  ON "RankedRatingEvent"("seasonId", "createdAt" DESC);

ALTER TABLE "SeasonReward"
  ADD COLUMN IF NOT EXISTS "status" VARCHAR(24) NOT NULL DEFAULT 'PENDING',
  ADD COLUMN IF NOT EXISTS "finalLeague" VARCHAR(16),
  ADD COLUMN IF NOT EXISTS "finalRating" INTEGER,
  ADD COLUMN IF NOT EXISTS "scAmount" INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS "cosmetics" JSONB NOT NULL DEFAULT '[]',
  ADD COLUMN IF NOT EXISTS "grantedAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "acknowledgedAt" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "failureReason" VARCHAR(96);

CREATE TABLE IF NOT EXISTS "SeasonPlayerRating" (
  "seasonId" UUID NOT NULL,
  "playerId" UUID NOT NULL,
  "initialRating" INTEGER NOT NULL DEFAULT 0,
  "currentRating" INTEGER NOT NULL DEFAULT 0,
  "highestRating" INTEGER NOT NULL DEFAULT 0,
  "currentLeague" VARCHAR(16) NOT NULL DEFAULT 'bronze',
  "highestLeague" VARCHAR(16) NOT NULL DEFAULT 'bronze',
  "verifiedMatches" INTEGER NOT NULL DEFAULT 0,
  "finalRating" INTEGER,
  "finalLeague" VARCHAR(16),
  "globalRank" INTEGER,
  "countryRank" INTEGER,
  "resetApplied" BOOLEAN NOT NULL DEFAULT false,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "SeasonPlayerRating_pkey" PRIMARY KEY ("seasonId", "playerId")
);

CREATE INDEX IF NOT EXISTS "SeasonPlayerRating_seasonId_currentRating_idx"
  ON "SeasonPlayerRating"("seasonId", "currentRating" DESC);
CREATE INDEX IF NOT EXISTS "SeasonPlayerRating_playerId_idx"
  ON "SeasonPlayerRating"("playerId");

ALTER TABLE "SeasonPlayerRating"
  ADD CONSTRAINT "SeasonPlayerRating_seasonId_fkey"
  FOREIGN KEY ("seasonId") REFERENCES "CompetitiveSeason"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "SeasonPlayerRating"
  ADD CONSTRAINT "SeasonPlayerRating_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE IF NOT EXISTS "SeasonFinalizationJob" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "seasonId" UUID NOT NULL,
  "status" VARCHAR(24) NOT NULL DEFAULT 'PENDING',
  "cursor" VARCHAR(64),
  "processedCount" INTEGER NOT NULL DEFAULT 0,
  "failedCount" INTEGER NOT NULL DEFAULT 0,
  "startedAt" TIMESTAMP(3),
  "completedAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "SeasonFinalizationJob_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "SeasonFinalizationJob_seasonId_key"
  ON "SeasonFinalizationJob"("seasonId");

ALTER TABLE "SeasonFinalizationJob"
  ADD CONSTRAINT "SeasonFinalizationJob_seasonId_fkey"
  FOREIGN KEY ("seasonId") REFERENCES "CompetitiveSeason"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "RankedRatingEvent"
  ADD CONSTRAINT "RankedRatingEvent_seasonId_fkey"
  FOREIGN KEY ("seasonId") REFERENCES "CompetitiveSeason"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- Season-exclusive cosmetics (not shop-purchasable).
INSERT INTO "CosmeticCatalogItem" ("id","category","rarity","titleKey","descriptionKey","unlockPolicy","priceSc","requiredPlayerLevel","requiredAchievementId","availabilityPolicy","catalogVersion","enabled","sortOrder") VALUES
('season_01_participant_badge','BADGE','COMMON','OS24_COS_PARTICIPANT_BADGE','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,900),
('season_01_silver_badge','BADGE','UNCOMMON','OS24_COS_SILVER_BADGE','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,901),
('season_01_gold_frame','FRAME','RARE','OS24_COS_GOLD_FRAME','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,902),
('season_01_platinum_avatar','AVATAR','EPIC','OS24_COS_PLATINUM_AVATAR','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,903),
('season_01_diamond_title','TITLE','EPIC','OS24_COS_DIAMOND_TITLE','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,904),
('season_01_master_frame','FRAME','LEGENDARY','OS24_COS_MASTER_FRAME','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,905),
('season_01_legend_frame','FRAME','LEGENDARY','OS24_COS_LEGEND_FRAME','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,906),
('season_01_legend_avatar','AVATAR','LEGENDARY','OS24_COS_LEGEND_AVATAR','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,907),
('season_01_legend_title','TITLE','LEGENDARY','OS24_COS_LEGEND_TITLE','OS24_COS_SEASON_REWARD','SEASON_REWARD',0,1,NULL,'SEASON',1,true,908)
ON CONFLICT ("id") DO NOTHING;

-- OS-21 Online Daily Challenges: challenge registry, official attempt slot, streak.

CREATE TABLE "OnlineDailyChallenge" (
  "utcDate" CHAR(10) NOT NULL,
  "challengeId" VARCHAR(96) NOT NULL,
  "seed" VARCHAR(32) NOT NULL,
  "rulesetVersion" INTEGER NOT NULL DEFAULT 2,
  "durationMs" INTEGER NOT NULL DEFAULT 3000,
  "status" VARCHAR(16) NOT NULL DEFAULT 'ACTIVE',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "OnlineDailyChallenge_pkey" PRIMARY KEY ("utcDate")
);

CREATE UNIQUE INDEX "OnlineDailyChallenge_challengeId_key" ON "OnlineDailyChallenge"("challengeId");

CREATE TABLE "OnlineDailyAttempt" (
  "playerId" UUID NOT NULL,
  "utcDate" CHAR(10) NOT NULL,
  "runId" UUID,
  "status" VARCHAR(24) NOT NULL DEFAULT 'RESERVED',
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "OnlineDailyAttempt_pkey" PRIMARY KEY ("playerId", "utcDate")
);

CREATE UNIQUE INDEX "OnlineDailyAttempt_runId_key" ON "OnlineDailyAttempt"("runId");
CREATE INDEX "OnlineDailyAttempt_status_idx" ON "OnlineDailyAttempt"("status");

ALTER TABLE "OnlineDailyAttempt"
  ADD CONSTRAINT "OnlineDailyAttempt_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "OnlineDailyAttempt"
  ADD CONSTRAINT "OnlineDailyAttempt_runId_fkey"
  FOREIGN KEY ("runId") REFERENCES "CompetitiveRun"("id") ON DELETE SET NULL ON UPDATE CASCADE;

CREATE TABLE "OnlineDailyStreak" (
  "playerId" UUID NOT NULL,
  "currentStreak" INTEGER NOT NULL DEFAULT 0,
  "longestStreak" INTEGER NOT NULL DEFAULT 0,
  "lastUtcDate" CHAR(10),
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "OnlineDailyStreak_pkey" PRIMARY KEY ("playerId")
);

ALTER TABLE "OnlineDailyStreak"
  ADD CONSTRAINT "OnlineDailyStreak_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Enrich completion row for history / leaderboard detail (additive nullable columns).
ALTER TABLE "DailyCompetitionCompletion"
  ADD COLUMN IF NOT EXISTS "challengeId" VARCHAR(96),
  ADD COLUMN IF NOT EXISTS "runId" UUID,
  ADD COLUMN IF NOT EXISTS "score" INTEGER,
  ADD COLUMN IF NOT EXISTS "correctAnswers" INTEGER,
  ADD COLUMN IF NOT EXISTS "incorrectAnswers" INTEGER,
  ADD COLUMN IF NOT EXISTS "timeoutCount" INTEGER,
  ADD COLUMN IF NOT EXISTS "averageReactionMs" INTEGER;

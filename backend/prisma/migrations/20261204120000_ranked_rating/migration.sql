-- OS-20 Ranked Play rating ledger (additive).
CREATE TABLE "RankedRating" (
    "playerId" UUID NOT NULL,
    "ratingPoints" INTEGER NOT NULL DEFAULT 0,
    "league" VARCHAR(16) NOT NULL DEFAULT 'bronze',
    "highestRatingPoints" INTEGER NOT NULL DEFAULT 0,
    "highestLeague" VARCHAR(16) NOT NULL DEFAULT 'bronze',
    "totalMatches" INTEGER NOT NULL DEFAULT 0,
    "totalCorrectAnswers" INTEGER NOT NULL DEFAULT 0,
    "totalIncorrectAnswers" INTEGER NOT NULL DEFAULT 0,
    "totalTimeouts" INTEGER NOT NULL DEFAULT 0,
    "totalReactionMs" BIGINT NOT NULL DEFAULT 0,
    "totalReactionSamples" INTEGER NOT NULL DEFAULT 0,
    "bestScore" INTEGER NOT NULL DEFAULT 0,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "RankedRating_pkey" PRIMARY KEY ("playerId"),
    CONSTRAINT "RankedRating_ratingPoints_nonnegative" CHECK ("ratingPoints" >= 0),
    CONSTRAINT "RankedRating_highest_nonnegative" CHECK ("highestRatingPoints" >= 0)
);

CREATE TABLE "RankedRatingEvent" (
    "id" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "competitiveRunId" UUID NOT NULL,
    "previousRating" INTEGER NOT NULL,
    "ratingDelta" INTEGER NOT NULL,
    "newRating" INTEGER NOT NULL,
    "previousLeague" VARCHAR(16) NOT NULL,
    "newLeague" VARCHAR(16) NOT NULL,
    "formulaVersion" INTEGER NOT NULL,
    "score" INTEGER NOT NULL,
    "correctAnswers" INTEGER NOT NULL,
    "incorrectAnswers" INTEGER NOT NULL,
    "timeoutCount" INTEGER NOT NULL,
    "averageReactionMs" INTEGER,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "RankedRatingEvent_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "RankedRatingEvent_competitiveRunId_key" ON "RankedRatingEvent"("competitiveRunId");
CREATE INDEX "RankedRating_ratingPoints_playerId_idx" ON "RankedRating"("ratingPoints" DESC, "playerId");
CREATE INDEX "RankedRating_league_ratingPoints_idx" ON "RankedRating"("league", "ratingPoints" DESC);
CREATE INDEX "RankedRatingEvent_playerId_createdAt_idx" ON "RankedRatingEvent"("playerId", "createdAt" DESC);

ALTER TABLE "RankedRating" ADD CONSTRAINT "RankedRating_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "RankedRatingEvent" ADD CONSTRAINT "RankedRatingEvent_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "RankedRatingEvent" ADD CONSTRAINT "RankedRatingEvent_competitiveRunId_fkey"
  FOREIGN KEY ("competitiveRunId") REFERENCES "CompetitiveRun"("id") ON DELETE CASCADE ON UPDATE CASCADE;

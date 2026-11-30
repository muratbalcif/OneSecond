-- CreateTable
CREATE TABLE "DailyCompetitionCompletion" (
    "playerId" UUID NOT NULL,
    "utcDate" CHAR(10) NOT NULL,
    "completedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "DailyCompetitionCompletion_pkey" PRIMARY KEY ("playerId","utcDate")
);

-- CreateTable
CREATE TABLE "SeasonReward" (
    "seasonId" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "entitlementId" VARCHAR(64) NOT NULL,
    "claimedAt" TIMESTAMP(3),

    CONSTRAINT "SeasonReward_pkey" PRIMARY KEY ("seasonId","playerId")
);

-- AddForeignKey
ALTER TABLE "DailyCompetitionCompletion" ADD CONSTRAINT "DailyCompetitionCompletion_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "SeasonReward" ADD CONSTRAINT "SeasonReward_seasonId_fkey" FOREIGN KEY ("seasonId") REFERENCES "CompetitiveSeason"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "SeasonReward" ADD CONSTRAINT "SeasonReward_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;


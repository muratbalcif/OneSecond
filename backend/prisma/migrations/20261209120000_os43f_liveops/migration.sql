-- AlterTable
ALTER TABLE "BotPlayer" ADD COLUMN     "retiredAt" TIMESTAMP(3);

-- AlterTable
ALTER TABLE "MatchTicket" ADD COLUMN     "policy" JSONB;

-- AlterTable
ALTER TABLE "MatchSession" ADD COLUMN     "policy" JSONB;

-- CreateTable
CREATE TABLE "ManagedChallenge" (
    "id" UUID NOT NULL,
    "kind" VARCHAR(24) NOT NULL,
    "title" VARCHAR(100) NOT NULL,
    "status" VARCHAR(16) NOT NULL DEFAULT 'DRAFT',
    "version" INTEGER NOT NULL DEFAULT 1,
    "startsAt" TIMESTAMP(3) NOT NULL,
    "endsAt" TIMESTAMP(3) NOT NULL,
    "rules" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "ManagedChallenge_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ManagedChallengeRevision" (
    "challengeId" UUID NOT NULL,
    "version" INTEGER NOT NULL,
    "definition" JSONB NOT NULL,
    "officialSeed" VARCHAR(32) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ManagedChallengeRevision_pkey" PRIMARY KEY ("challengeId","version")
);

-- CreateTable
CREATE TABLE "ManagedChallengeAttempt" (
    "runId" UUID NOT NULL,
    "challengeId" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "version" INTEGER NOT NULL,
    "idempotencyKey" VARCHAR(96) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ManagedChallengeAttempt_pkey" PRIMARY KEY ("runId")
);

-- CreateTable
CREATE TABLE "ManagedChallengeReward" (
    "challengeId" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "runId" UUID NOT NULL,
    "status" VARCHAR(16) NOT NULL DEFAULT 'PENDING',
    "sc" INTEGER NOT NULL,
    "cosmetics" JSONB NOT NULL,
    "failureCode" VARCHAR(32),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "grantedAt" TIMESTAMP(3),

    CONSTRAINT "ManagedChallengeReward_pkey" PRIMARY KEY ("challengeId","playerId")
);

-- CreateIndex
CREATE INDEX "ManagedChallenge_status_startsAt_idx" ON "ManagedChallenge"("status", "startsAt");

-- CreateIndex
CREATE INDEX "ManagedChallenge_status_endsAt_idx" ON "ManagedChallenge"("status", "endsAt");

-- CreateIndex
CREATE INDEX "ManagedChallenge_kind_status_startsAt_idx" ON "ManagedChallenge"("kind", "status", "startsAt");

-- CreateIndex
CREATE INDEX "ManagedChallengeAttempt_challengeId_playerId_idx" ON "ManagedChallengeAttempt"("challengeId", "playerId");

-- CreateIndex
CREATE UNIQUE INDEX "ManagedChallengeAttempt_challengeId_playerId_idempotencyKey_key" ON "ManagedChallengeAttempt"("challengeId", "playerId", "idempotencyKey");

-- CreateIndex
CREATE INDEX "ManagedChallengeReward_status_createdAt_idx" ON "ManagedChallengeReward"("status", "createdAt");

-- CreateIndex
CREATE INDEX "ManagedChallengeReward_challengeId_status_playerId_idx" ON "ManagedChallengeReward"("challengeId", "status", "playerId");

-- CreateIndex
CREATE INDEX "MatchSession_createdAt_kind_idx" ON "MatchSession"("createdAt", "kind");

-- AddForeignKey
ALTER TABLE "ManagedChallengeRevision" ADD CONSTRAINT "ManagedChallengeRevision_challengeId_fkey" FOREIGN KEY ("challengeId") REFERENCES "ManagedChallenge"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ManagedChallengeAttempt" ADD CONSTRAINT "ManagedChallengeAttempt_runId_fkey" FOREIGN KEY ("runId") REFERENCES "CompetitiveRun"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ManagedChallengeAttempt" ADD CONSTRAINT "ManagedChallengeAttempt_challengeId_fkey" FOREIGN KEY ("challengeId") REFERENCES "ManagedChallenge"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ManagedChallengeReward" ADD CONSTRAINT "ManagedChallengeReward_challengeId_fkey" FOREIGN KEY ("challengeId") REFERENCES "ManagedChallenge"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ManagedChallengeReward" ADD CONSTRAINT "ManagedChallengeReward_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;


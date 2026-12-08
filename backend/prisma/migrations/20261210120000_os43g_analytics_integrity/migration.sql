-- AlterTable
ALTER TABLE "RankedRatingCorrection" ADD COLUMN     "requestBodyHash" VARCHAR(64),
ADD COLUMN     "requestKeyHash" VARCHAR(64);

-- AlterTable
ALTER TABLE "PlayerReport" ADD COLUMN     "priority" VARCHAR(8) NOT NULL DEFAULT 'NORMAL';

-- CreateTable
CREATE TABLE "AnalyticsEvent" (
    "playerId" UUID NOT NULL,
    "id" UUID NOT NULL,
    "version" INTEGER NOT NULL,
    "type" VARCHAR(32) NOT NULL,
    "occurredAt" TIMESTAMP(3) NOT NULL,
    "platform" VARCHAR(8) NOT NULL,
    "locale" VARCHAR(2) NOT NULL,
    "appVersion" VARCHAR(16) NOT NULL,
    "sessionId" UUID,
    "mode" VARCHAR(16),
    "game" VARCHAR(40),
    "difficulty" INTEGER,
    "outcome" VARCHAR(16),
    "reactionMs" INTEGER,
    "durationMs" INTEGER,
    "stage" VARCHAR(24),

    CONSTRAINT "AnalyticsEvent_pkey" PRIMARY KEY ("playerId","id")
);

-- CreateTable
CREATE TABLE "CompetitiveRiskSignal" (
    "runId" UUID NOT NULL,
    "code" VARCHAR(40) NOT NULL,
    "evidence" JSONB NOT NULL,
    "reviewStatus" VARCHAR(12) NOT NULL DEFAULT 'PENDING',
    "reviewedBy" VARCHAR(64),
    "reviewedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "CompetitiveRiskSignal_pkey" PRIMARY KEY ("runId","code")
);

-- CreateIndex
CREATE INDEX "AnalyticsEvent_occurredAt_playerId_id_idx" ON "AnalyticsEvent"("occurredAt", "playerId", "id");

-- CreateIndex
CREATE INDEX "AnalyticsEvent_type_occurredAt_idx" ON "AnalyticsEvent"("type", "occurredAt");

-- CreateIndex
CREATE INDEX "AnalyticsEvent_playerId_type_occurredAt_idx" ON "AnalyticsEvent"("playerId", "type", "occurredAt");

-- CreateIndex
CREATE INDEX "CompetitiveRiskSignal_createdAt_runId_code_idx" ON "CompetitiveRiskSignal"("createdAt", "runId", "code");

-- CreateIndex
CREATE INDEX "CompetitiveRiskSignal_code_createdAt_idx" ON "CompetitiveRiskSignal"("code", "createdAt");

-- CreateIndex
CREATE INDEX "CompetitiveRiskSignal_reviewStatus_createdAt_idx" ON "CompetitiveRiskSignal"("reviewStatus", "createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "RankedRatingCorrection_requestKeyHash_key" ON "RankedRatingCorrection"("requestKeyHash");

-- CreateIndex
CREATE INDEX "CompetitiveScore_playerId_partition_acceptedAt_idx" ON "CompetitiveScore"("playerId", "partition", "acceptedAt");

-- CreateIndex
CREATE INDEX "RankedRatingEvent_createdAt_idx" ON "RankedRatingEvent"("createdAt");

-- CreateIndex
CREATE INDEX "ManagedChallengeAttempt_createdAt_idx" ON "ManagedChallengeAttempt"("createdAt");

-- CreateIndex
CREATE INDEX "PlayerReport_priority_reviewStatus_createdAt_idx" ON "PlayerReport"("priority", "reviewStatus", "createdAt");

-- CreateIndex
CREATE INDEX "MonetizationPurchase_verifiedAt_idx" ON "MonetizationPurchase"("verifiedAt");

-- CreateIndex
CREATE INDEX "MonetizationPurchase_revokedAt_idx" ON "MonetizationPurchase"("revokedAt");

-- AddForeignKey
ALTER TABLE "AnalyticsEvent" ADD CONSTRAINT "AnalyticsEvent_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "CompetitiveRiskSignal" ADD CONSTRAINT "CompetitiveRiskSignal_runId_fkey" FOREIGN KEY ("runId") REFERENCES "CompetitiveRun"("id") ON DELETE CASCADE ON UPDATE CASCADE;


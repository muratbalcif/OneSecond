-- OS-43A administrative API. Additive only: new tables, nullable/defaulted columns, indexes.
ALTER TABLE "CompetitiveSeason" ADD COLUMN IF NOT EXISTS "rulesConfig" JSONB;

ALTER TABLE "PlayerReport" ADD COLUMN IF NOT EXISTS "assignedTo" VARCHAR(64),
ADD COLUMN IF NOT EXISTS "evidence" JSONB NOT NULL DEFAULT '[]',
ADD COLUMN IF NOT EXISTS "resolution" VARCHAR(32),
ADD COLUMN IF NOT EXISTS "resolvedAt" TIMESTAMP(3),
ADD COLUMN IF NOT EXISTS "resolvedBy" VARCHAR(64);

-- CreateTable
CREATE TABLE IF NOT EXISTS "AdminAuditLog" (
    "id" UUID NOT NULL,
    "actorId" VARCHAR(64) NOT NULL,
    "actorRole" VARCHAR(32) NOT NULL,
    "keyId" VARCHAR(32) NOT NULL,
    "action" VARCHAR(64) NOT NULL,
    "targetType" VARCHAR(32),
    "targetId" VARCHAR(128),
    "previousState" JSONB,
    "newState" JSONB,
    "reason" VARCHAR(500),
    "requestId" VARCHAR(64),
    "outcome" VARCHAR(16) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AdminAuditLog_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE IF NOT EXISTS "AdminRequestNonce" (
    "keyId" VARCHAR(32) NOT NULL,
    "nonce" VARCHAR(64) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AdminRequestNonce_pkey" PRIMARY KEY ("keyId","nonce")
);

-- CreateTable
CREATE TABLE IF NOT EXISTS "AdminIdempotencyKey" (
    "keyId" VARCHAR(32) NOT NULL,
    "idempotencyKey" VARCHAR(96) NOT NULL,
    "actorId" VARCHAR(64) NOT NULL,
    "method" VARCHAR(8) NOT NULL,
    "path" VARCHAR(256) NOT NULL,
    "requestHash" CHAR(64) NOT NULL,
    "status" VARCHAR(16) NOT NULL,
    "statusCode" INTEGER,
    "response" JSONB,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AdminIdempotencyKey_pkey" PRIMARY KEY ("keyId","idempotencyKey")
);

-- CreateTable
CREATE TABLE IF NOT EXISTS "PlayerSuspension" (
    "id" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "kind" VARCHAR(16) NOT NULL,
    "reason" VARCHAR(500) NOT NULL,
    "actorId" VARCHAR(64) NOT NULL,
    "startsAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "endsAt" TIMESTAMP(3),
    "liftedAt" TIMESTAMP(3),
    "liftedBy" VARCHAR(64),
    "liftReason" VARCHAR(500),
    "appealStatus" VARCHAR(16),
    "appealNote" VARCHAR(1000),
    "appealReviewedBy" VARCHAR(64),
    "appealReviewedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PlayerSuspension_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE IF NOT EXISTS "AdminNote" (
    "id" UUID NOT NULL,
    "targetType" VARCHAR(16) NOT NULL,
    "targetId" VARCHAR(64) NOT NULL,
    "body" VARCHAR(2000) NOT NULL,
    "actorId" VARCHAR(64) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AdminNote_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE IF NOT EXISTS "LiveConfigVersion" (
    "id" UUID NOT NULL,
    "domain" VARCHAR(32) NOT NULL,
    "version" INTEGER NOT NULL,
    "status" VARCHAR(16) NOT NULL,
    "payload" JSONB NOT NULL,
    "minClientVersion" VARCHAR(16),
    "note" VARCHAR(500),
    "basedOn" INTEGER,
    "createdBy" VARCHAR(64) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "publishedBy" VARCHAR(64),
    "publishedAt" TIMESTAMP(3),

    CONSTRAINT "LiveConfigVersion_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE IF NOT EXISTS "RankedRatingCorrection" (
    "id" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "seasonId" UUID,
    "competitiveRunId" UUID,
    "kind" VARCHAR(24) NOT NULL,
    "previousRating" INTEGER NOT NULL,
    "delta" INTEGER NOT NULL,
    "newRating" INTEGER NOT NULL,
    "previousLeague" VARCHAR(16) NOT NULL,
    "newLeague" VARCHAR(16) NOT NULL,
    "reason" VARCHAR(500) NOT NULL,
    "actorId" VARCHAR(64) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "RankedRatingCorrection_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminAuditLog_createdAt_idx" ON "AdminAuditLog"("createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminAuditLog_targetType_targetId_createdAt_idx" ON "AdminAuditLog"("targetType", "targetId", "createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminAuditLog_actorId_createdAt_idx" ON "AdminAuditLog"("actorId", "createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminAuditLog_action_createdAt_idx" ON "AdminAuditLog"("action", "createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminRequestNonce_createdAt_idx" ON "AdminRequestNonce"("createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminIdempotencyKey_createdAt_idx" ON "AdminIdempotencyKey"("createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "PlayerSuspension_playerId_liftedAt_idx" ON "PlayerSuspension"("playerId", "liftedAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "PlayerSuspension_appealStatus_idx" ON "PlayerSuspension"("appealStatus");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "AdminNote_targetType_targetId_createdAt_idx" ON "AdminNote"("targetType", "targetId", "createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "LiveConfigVersion_domain_status_idx" ON "LiveConfigVersion"("domain", "status");

-- CreateIndex
CREATE UNIQUE INDEX IF NOT EXISTS "LiveConfigVersion_domain_version_key" ON "LiveConfigVersion"("domain", "version");

-- CreateIndex
CREATE UNIQUE INDEX IF NOT EXISTS "RankedRatingCorrection_competitiveRunId_key" ON "RankedRatingCorrection"("competitiveRunId");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "RankedRatingCorrection_playerId_createdAt_idx" ON "RankedRatingCorrection"("playerId", "createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "CompetitiveRun_issuedAt_idx" ON "CompetitiveRun"("issuedAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "CompetitiveRun_status_issuedAt_idx" ON "CompetitiveRun"("status", "issuedAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "CurrencyTransaction_createdAt_idx" ON "CurrencyTransaction"("createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "Player_createdAt_idx" ON "Player"("createdAt");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "PlayerReport_reviewStatus_createdAt_idx" ON "PlayerReport"("reviewStatus", "createdAt");

-- AddForeignKey
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'PlayerSuspension_playerId_fkey') THEN
    ALTER TABLE "PlayerSuspension" ADD CONSTRAINT "PlayerSuspension_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;

-- AddForeignKey
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'RankedRatingCorrection_playerId_fkey') THEN
    ALTER TABLE "RankedRatingCorrection" ADD CONSTRAINT "RankedRatingCorrection_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;

-- Dashboard date-range indexes (bounded admin queries).
CREATE INDEX IF NOT EXISTS "MatchTicket_createdAt_idx" ON "MatchTicket"("createdAt");
CREATE INDEX IF NOT EXISTS "RewardedAdGrant_createdAt_idx" ON "RewardedAdGrant"("createdAt");
CREATE INDEX IF NOT EXISTS "MonetizationPurchase_createdAt_idx" ON "MonetizationPurchase"("createdAt");
CREATE INDEX IF NOT EXISTS "Duel_createdAt_idx" ON "Duel"("createdAt");
CREATE INDEX IF NOT EXISTS "OnlineDailyAttempt_utcDate_status_idx" ON "OnlineDailyAttempt"("utcDate", "status");
CREATE INDEX IF NOT EXISTS "DailyCompetitionCompletion_utcDate_idx" ON "DailyCompetitionCompletion"("utcDate");

-- Audit records are append-only through the application.
CREATE OR REPLACE FUNCTION admin_audit_append_only() RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION 'AdminAuditLog is append-only';
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS "AdminAuditLog_append_only" ON "AdminAuditLog";
CREATE TRIGGER "AdminAuditLog_append_only" BEFORE UPDATE OR DELETE ON "AdminAuditLog"
  FOR EACH ROW EXECUTE FUNCTION admin_audit_append_only();

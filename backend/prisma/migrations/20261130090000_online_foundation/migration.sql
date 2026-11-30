-- CreateTable
CREATE TABLE "CompetitiveRun" (
    "id" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "partition" TEXT NOT NULL,
    "config" JSONB NOT NULL,
    "seed" TEXT NOT NULL,
    "issuedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "evidence" JSONB,
    "status" TEXT NOT NULL DEFAULT 'PENDING',
    "receipt" JSONB,
    "submissionKey" TEXT,

    CONSTRAINT "CompetitiveRun_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "CompetitiveScore" (
    "runId" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "partition" TEXT NOT NULL,
    "score" INTEGER NOT NULL,
    "acceptedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "CompetitiveScore_pkey" PRIMARY KEY ("runId")
);

-- CreateTable
CREATE TABLE "CompetitiveSeason" (
    "id" UUID NOT NULL,
    "nameKey" TEXT NOT NULL,
    "startsAt" TIMESTAMP(3) NOT NULL,
    "endsAt" TIMESTAMP(3) NOT NULL,
    "rulesetVersion" INTEGER NOT NULL DEFAULT 1,
    "status" TEXT NOT NULL DEFAULT 'UPCOMING',
    "rewardPolicyVersion" INTEGER NOT NULL DEFAULT 1,

    CONSTRAINT "CompetitiveSeason_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Player" (
    "id" UUID NOT NULL,
    "publicCode" VARCHAR(9) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "deletingAt" TIMESTAMP(3),

    CONSTRAINT "Player_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "PlayerIdentity" (
    "firebaseUid" VARCHAR(128) NOT NULL,
    "playerId" UUID NOT NULL,

    CONSTRAINT "PlayerIdentity_pkey" PRIMARY KEY ("firebaseUid")
);

-- CreateTable
CREATE TABLE "PlayerProfile" (
    "playerId" UUID NOT NULL,
    "displayName" VARCHAR(24),
    "avatarId" VARCHAR(64) NOT NULL DEFAULT 'avatar_default',
    "country" CHAR(2),
    "publicProfile" BOOLEAN NOT NULL DEFAULT true,
    "friendRequests" BOOLEAN NOT NULL DEFAULT true,
    "duelInvites" BOOLEAN NOT NULL DEFAULT true,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "PlayerProfile_pkey" PRIMARY KEY ("playerId")
);

-- CreateTable
CREATE TABLE "PlayerSettings" (
    "playerId" UUID NOT NULL,
    "values" JSONB NOT NULL DEFAULT '{}',

    CONSTRAINT "PlayerSettings_pkey" PRIMARY KEY ("playerId")
);

-- CreateTable
CREATE TABLE "PlayerDevice" (
    "playerId" UUID NOT NULL,
    "deviceId" VARCHAR(128) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "PlayerDevice_pkey" PRIMARY KEY ("playerId","deviceId")
);

-- CreateTable
CREATE TABLE "PlayerProgression" (
    "playerId" UUID NOT NULL,
    "revision" INTEGER NOT NULL DEFAULT 0,
    "snapshot" JSONB NOT NULL DEFAULT '{}',

    CONSTRAINT "PlayerProgression_pkey" PRIMARY KEY ("playerId")
);

-- CreateTable
CREATE TABLE "PlayerAchievement" (
    "playerId" UUID NOT NULL,
    "achievementId" VARCHAR(64) NOT NULL,
    "unlockedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PlayerAchievement_pkey" PRIMARY KEY ("playerId","achievementId")
);

-- CreateTable
CREATE TABLE "PlayerEntitlement" (
    "playerId" UUID NOT NULL,
    "entitlementId" VARCHAR(64) NOT NULL,
    "earnedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PlayerEntitlement_pkey" PRIMARY KEY ("playerId","entitlementId")
);

-- CreateTable
CREATE TABLE "ProgressionTransaction" (
    "id" VARCHAR(160) NOT NULL,
    "playerId" UUID NOT NULL,
    "kind" VARCHAR(32) NOT NULL,
    "payload" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ProgressionTransaction_pkey" PRIMARY KEY ("playerId","id")
);

-- CreateTable
CREATE TABLE "FriendRequest" (
    "id" UUID NOT NULL,
    "senderId" UUID NOT NULL,
    "recipientId" UUID NOT NULL,
    "pairKey" VARCHAR(73) NOT NULL,
    "state" VARCHAR(16) NOT NULL DEFAULT 'PENDING',
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "FriendRequest_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Friendship" (
    "id" UUID NOT NULL,
    "lowId" UUID NOT NULL,
    "highId" UUID NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "Friendship_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "PlayerBlock" (
    "blockerId" UUID NOT NULL,
    "blockedId" UUID NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PlayerBlock_pkey" PRIMARY KEY ("blockerId","blockedId")
);

-- CreateTable
CREATE TABLE "PlayerReport" (
    "id" UUID NOT NULL,
    "reporterId" UUID NOT NULL,
    "targetId" UUID NOT NULL,
    "category" VARCHAR(32) NOT NULL,
    "detail" VARCHAR(500),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "PlayerReport_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "Duel" (
    "id" UUID NOT NULL,
    "creatorId" UUID NOT NULL,
    "inviteeId" UUID NOT NULL,
    "state" VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    "seed" VARCHAR(96) NOT NULL,
    "durationMs" INTEGER NOT NULL,
    "capability" VARCHAR(64) NOT NULL,
    "rulesetVersion" INTEGER NOT NULL,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "Duel_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "DuelParticipant" (
    "duelId" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "runId" UUID,
    "score" INTEGER,

    CONSTRAINT "DuelParticipant_pkey" PRIMARY KEY ("duelId","playerId")
);

-- CreateTable
CREATE TABLE "DuelResult" (
    "duelId" UUID NOT NULL,
    "winnerId" UUID,
    "resolvedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "DuelResult_pkey" PRIMARY KEY ("duelId")
);

-- CreateTable
CREATE TABLE "SyncOperation" (
    "id" VARCHAR(128) NOT NULL,
    "playerId" UUID NOT NULL,
    "deviceId" VARCHAR(128) NOT NULL,
    "digest" CHAR(64) NOT NULL,
    "revision" INTEGER NOT NULL,
    "payload" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "SyncOperation_pkey" PRIMARY KEY ("playerId","id")
);

-- CreateTable
CREATE TABLE "ModerationAction" (
    "id" UUID NOT NULL,
    "targetId" UUID NOT NULL,
    "operation" VARCHAR(32) NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ModerationAction_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "AuditLog" (
    "id" UUID NOT NULL,
    "playerId" UUID,
    "action" VARCHAR(64) NOT NULL,
    "requestId" VARCHAR(64),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "AuditLog_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "CompetitiveRun_playerId_issuedAt_idx" ON "CompetitiveRun"("playerId", "issuedAt");

-- CreateIndex
CREATE INDEX "CompetitiveScore_partition_acceptedAt_idx" ON "CompetitiveScore"("partition", "acceptedAt");

-- CreateIndex
CREATE INDEX "CompetitiveScore_playerId_partition_idx" ON "CompetitiveScore"("playerId", "partition");

-- CreateIndex
CREATE INDEX "CompetitiveSeason_startsAt_endsAt_idx" ON "CompetitiveSeason"("startsAt", "endsAt");

-- CreateIndex
CREATE UNIQUE INDEX "Player_publicCode_key" ON "Player"("publicCode");

-- CreateIndex
CREATE UNIQUE INDEX "PlayerIdentity_playerId_key" ON "PlayerIdentity"("playerId");

-- CreateIndex
CREATE INDEX "PlayerProfile_country_publicProfile_idx" ON "PlayerProfile"("country", "publicProfile");

-- CreateIndex
CREATE UNIQUE INDEX "FriendRequest_pairKey_key" ON "FriendRequest"("pairKey");

-- CreateIndex
CREATE INDEX "FriendRequest_senderId_state_createdAt_idx" ON "FriendRequest"("senderId", "state", "createdAt");

-- CreateIndex
CREATE INDEX "FriendRequest_recipientId_state_createdAt_idx" ON "FriendRequest"("recipientId", "state", "createdAt");

-- CreateIndex
CREATE INDEX "Friendship_highId_idx" ON "Friendship"("highId");

-- CreateIndex
CREATE UNIQUE INDEX "Friendship_lowId_highId_key" ON "Friendship"("lowId", "highId");

-- CreateIndex
CREATE INDEX "PlayerBlock_blockedId_idx" ON "PlayerBlock"("blockedId");

-- CreateIndex
CREATE INDEX "PlayerReport_targetId_createdAt_idx" ON "PlayerReport"("targetId", "createdAt");

-- CreateIndex
CREATE INDEX "PlayerReport_reporterId_createdAt_idx" ON "PlayerReport"("reporterId", "createdAt");

-- CreateIndex
CREATE INDEX "Duel_creatorId_state_createdAt_idx" ON "Duel"("creatorId", "state", "createdAt");

-- CreateIndex
CREATE INDEX "Duel_inviteeId_state_createdAt_idx" ON "Duel"("inviteeId", "state", "createdAt");

-- CreateIndex
CREATE UNIQUE INDEX "DuelParticipant_runId_key" ON "DuelParticipant"("runId");

-- CreateIndex
CREATE INDEX "DuelParticipant_playerId_idx" ON "DuelParticipant"("playerId");

-- CreateIndex
CREATE INDEX "SyncOperation_playerId_revision_idx" ON "SyncOperation"("playerId", "revision");

-- CreateIndex
CREATE INDEX "ModerationAction_targetId_createdAt_idx" ON "ModerationAction"("targetId", "createdAt");

-- CreateIndex
CREATE INDEX "AuditLog_createdAt_idx" ON "AuditLog"("createdAt");

-- CreateIndex
CREATE INDEX "AuditLog_playerId_createdAt_idx" ON "AuditLog"("playerId", "createdAt");

-- AddForeignKey
ALTER TABLE "CompetitiveRun" ADD CONSTRAINT "CompetitiveRun_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "CompetitiveScore" ADD CONSTRAINT "CompetitiveScore_runId_fkey" FOREIGN KEY ("runId") REFERENCES "CompetitiveRun"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "CompetitiveScore" ADD CONSTRAINT "CompetitiveScore_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerIdentity" ADD CONSTRAINT "PlayerIdentity_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerProfile" ADD CONSTRAINT "PlayerProfile_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerSettings" ADD CONSTRAINT "PlayerSettings_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerDevice" ADD CONSTRAINT "PlayerDevice_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerProgression" ADD CONSTRAINT "PlayerProgression_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerAchievement" ADD CONSTRAINT "PlayerAchievement_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerEntitlement" ADD CONSTRAINT "PlayerEntitlement_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ProgressionTransaction" ADD CONSTRAINT "ProgressionTransaction_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "FriendRequest" ADD CONSTRAINT "FriendRequest_senderId_fkey" FOREIGN KEY ("senderId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "FriendRequest" ADD CONSTRAINT "FriendRequest_recipientId_fkey" FOREIGN KEY ("recipientId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Friendship" ADD CONSTRAINT "Friendship_lowId_fkey" FOREIGN KEY ("lowId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Friendship" ADD CONSTRAINT "Friendship_highId_fkey" FOREIGN KEY ("highId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerBlock" ADD CONSTRAINT "PlayerBlock_blockerId_fkey" FOREIGN KEY ("blockerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerBlock" ADD CONSTRAINT "PlayerBlock_blockedId_fkey" FOREIGN KEY ("blockedId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerReport" ADD CONSTRAINT "PlayerReport_reporterId_fkey" FOREIGN KEY ("reporterId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "PlayerReport" ADD CONSTRAINT "PlayerReport_targetId_fkey" FOREIGN KEY ("targetId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Duel" ADD CONSTRAINT "Duel_creatorId_fkey" FOREIGN KEY ("creatorId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Duel" ADD CONSTRAINT "Duel_inviteeId_fkey" FOREIGN KEY ("inviteeId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DuelParticipant" ADD CONSTRAINT "DuelParticipant_duelId_fkey" FOREIGN KEY ("duelId") REFERENCES "Duel"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DuelParticipant" ADD CONSTRAINT "DuelParticipant_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DuelResult" ADD CONSTRAINT "DuelResult_duelId_fkey" FOREIGN KEY ("duelId") REFERENCES "Duel"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DuelResult" ADD CONSTRAINT "DuelResult_winnerId_fkey" FOREIGN KEY ("winnerId") REFERENCES "Player"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "SyncOperation" ADD CONSTRAINT "SyncOperation_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "ModerationAction" ADD CONSTRAINT "ModerationAction_targetId_fkey" FOREIGN KEY ("targetId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "AuditLog" ADD CONSTRAINT "AuditLog_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE SET NULL ON UPDATE CASCADE;


-- Protect invariants across every write path.
ALTER TABLE "Player" ADD CONSTRAINT "Player_publicCode_format"
    CHECK ("publicCode" ~ '^OS-[A-HJ-NP-Z2-9]{6}$');
ALTER TABLE "Friendship" ADD CONSTRAINT "Friendship_canonical_pair"
    CHECK ("lowId" < "highId");
ALTER TABLE "FriendRequest" ADD CONSTRAINT "FriendRequest_distinct_players"
    CHECK ("senderId" <> "recipientId");
ALTER TABLE "PlayerBlock" ADD CONSTRAINT "PlayerBlock_distinct_players"
    CHECK ("blockerId" <> "blockedId");
ALTER TABLE "Duel" ADD CONSTRAINT "Duel_distinct_players"
    CHECK ("creatorId" <> "inviteeId");
ALTER TABLE "Duel" ADD CONSTRAINT "Duel_duration_ms"
    CHECK ("durationMs" IN (1000, 2000, 3000, 4000, 5000));
ALTER TABLE "CompetitiveScore" ADD CONSTRAINT "CompetitiveScore_nonnegative_score"
    CHECK ("score" >= 0);
ALTER TABLE "CompetitiveSeason" ADD CONSTRAINT "CompetitiveSeason_time_order"
    CHECK ("startsAt" < "endsAt");

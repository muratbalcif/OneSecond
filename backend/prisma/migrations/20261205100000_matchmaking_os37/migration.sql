-- OS-37: Smart Matchmaking queue, match sessions (real duel or AI bot) and separate AI battle stats.

CREATE TABLE "MatchTicket" (
    "id" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "state" VARCHAR(16) NOT NULL DEFAULT 'SEARCHING',
    "skill" INTEGER NOT NULL,
    "autoBotFallback" BOOLEAN NOT NULL DEFAULT false,
    "idempotencyKey" VARCHAR(64) NOT NULL,
    "keepSearchingUntil" TIMESTAMP(3),
    "lastSeenAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "sessionId" UUID,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "MatchTicket_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "MatchTicket_state_check" CHECK ("state" IN ('SEARCHING', 'MATCH_FOUND', 'AI_FALLBACK', 'CANCELLED', 'EXPIRED'))
);

CREATE UNIQUE INDEX "MatchTicket_playerId_idempotencyKey_key" ON "MatchTicket"("playerId", "idempotencyKey");
CREATE INDEX "MatchTicket_state_skill_idx" ON "MatchTicket"("state", "skill");
CREATE INDEX "MatchTicket_playerId_state_idx" ON "MatchTicket"("playerId", "state");
-- One searching ticket per player, enforced by the database.
CREATE UNIQUE INDEX "MatchTicket_one_searching" ON "MatchTicket"("playerId") WHERE "state" = 'SEARCHING';

CREATE TABLE "MatchSession" (
    "id" UUID NOT NULL,
    "kind" VARCHAR(8) NOT NULL,
    "state" VARCHAR(16) NOT NULL DEFAULT 'READY',
    "playerAId" UUID NOT NULL,
    "playerBId" UUID,
    "duelId" UUID,
    "botDifficulty" VARCHAR(16),
    "seed" VARCHAR(64) NOT NULL,
    "rounds" INTEGER NOT NULL DEFAULT 10,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "result" JSONB,
    "completedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "MatchSession_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "MatchSession_kind_check" CHECK ("kind" IN ('REAL', 'BOT')),
    CONSTRAINT "MatchSession_state_check" CHECK ("state" IN ('READY', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'EXPIRED')),
    CONSTRAINT "MatchSession_shape_check" CHECK (
        ("kind" = 'REAL' AND "playerBId" IS NOT NULL AND "duelId" IS NOT NULL AND "botDifficulty" IS NULL)
        OR ("kind" = 'BOT' AND "playerBId" IS NULL AND "duelId" IS NULL AND "botDifficulty" IS NOT NULL))
);

CREATE UNIQUE INDEX "MatchSession_duelId_key" ON "MatchSession"("duelId");
CREATE INDEX "MatchSession_playerAId_state_idx" ON "MatchSession"("playerAId", "state");
CREATE INDEX "MatchSession_playerBId_state_idx" ON "MatchSession"("playerBId", "state");

CREATE TABLE "PlayerAiStats" (
    "playerId" UUID NOT NULL,
    "played" INTEGER NOT NULL DEFAULT 0,
    "wins" INTEGER NOT NULL DEFAULT 0,
    "losses" INTEGER NOT NULL DEFAULT 0,
    "draws" INTEGER NOT NULL DEFAULT 0,
    "highestDefeated" INTEGER NOT NULL DEFAULT -1,
    "xpDay" VARCHAR(10) NOT NULL DEFAULT '',
    "xpToday" INTEGER NOT NULL DEFAULT 0,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "PlayerAiStats_pkey" PRIMARY KEY ("playerId")
);

ALTER TABLE "MatchTicket" ADD CONSTRAINT "MatchTicket_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "MatchSession" ADD CONSTRAINT "MatchSession_playerAId_fkey"
  FOREIGN KEY ("playerAId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "MatchSession" ADD CONSTRAINT "MatchSession_playerBId_fkey"
  FOREIGN KEY ("playerBId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "PlayerAiStats" ADD CONSTRAINT "PlayerAiStats_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- Match setup rules. Additive: rows created before it stay null and keep legacy catalog rounds.
ALTER TABLE "Duel" ADD COLUMN "difficulty" VARCHAR(16), ADD COLUMN "roundDurationMs" INTEGER;
ALTER TABLE "MatchSession" ADD COLUMN "difficulty" VARCHAR(16), ADD COLUMN "roundDurationMs" INTEGER;
ALTER TABLE "MatchTicket" ADD COLUMN "rulesKey" VARCHAR(24);
CREATE INDEX "MatchTicket_state_rulesKey_idx" ON "MatchTicket"("state", "rulesKey");

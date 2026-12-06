-- OS-44: additive identity backfill. Every player gets the default public profile row so friends,
-- search and duels can resolve them. Existing rows, friendships, duels, wallets and purchases are untouched.
INSERT INTO "PlayerProfile" ("playerId", "updatedAt")
SELECT p."id", CURRENT_TIMESTAMP
FROM "Player" p
WHERE NOT EXISTS (SELECT 1 FROM "PlayerProfile" pp WHERE pp."playerId" = p."id")
ON CONFLICT ("playerId") DO NOTHING;

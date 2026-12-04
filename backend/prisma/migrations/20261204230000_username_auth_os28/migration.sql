-- OS-28: username + password credentials bound to existing PlayerIdentity.

CREATE TABLE "PlayerCredential" (
    "id" UUID NOT NULL,
    "playerId" UUID NOT NULL,
    "username" VARCHAR(20) NOT NULL,
    "normalizedUsername" VARCHAR(20) NOT NULL,
    "passwordHash" TEXT NOT NULL,
    "recoveryCodeHash" TEXT NOT NULL,
    "recoveryEmail" VARCHAR(254),
    "recoveryEmailVerifiedAt" TIMESTAMP(3),
    "passwordChangedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "tokenVersion" INTEGER NOT NULL DEFAULT 0,
    "lastLoginAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "PlayerCredential_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "PlayerCredential_tokenVersion_nonneg" CHECK ("tokenVersion" >= 0)
);

CREATE UNIQUE INDEX "PlayerCredential_playerId_key" ON "PlayerCredential"("playerId");
CREATE UNIQUE INDEX "PlayerCredential_normalizedUsername_key" ON "PlayerCredential"("normalizedUsername");
CREATE INDEX "PlayerCredential_lastLoginAt_idx" ON "PlayerCredential"("lastLoginAt");

ALTER TABLE "PlayerCredential"
  ADD CONSTRAINT "PlayerCredential_playerId_fkey"
  FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE;

CREATE TABLE "StoreProduct" (
  "id" VARCHAR(128) NOT NULL,
  "platform" VARCHAR(16) NOT NULL,
  "productType" VARCHAR(24) NOT NULL,
  "enabled" BOOLEAN NOT NULL DEFAULT false,
  "catalogVersion" INTEGER NOT NULL DEFAULT 1,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "StoreProduct_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "StoreProduct_platform_id_key" UNIQUE ("platform", "id")
);
CREATE INDEX "StoreProduct_platform_enabled_idx" ON "StoreProduct"("platform", "enabled");

CREATE TABLE "MonetizationPurchase" (
  "id" UUID NOT NULL,
  "playerId" UUID NOT NULL,
  "productId" VARCHAR(128) NOT NULL,
  "platform" VARCHAR(16) NOT NULL,
  "transactionId" VARCHAR(256) NOT NULL,
  "originalTransactionId" VARCHAR(256),
  "status" VARCHAR(16) NOT NULL DEFAULT 'PENDING',
  "environment" VARCHAR(16) NOT NULL DEFAULT 'UNKNOWN',
  "verifiedAt" TIMESTAMP(3),
  "revokedAt" TIMESTAMP(3),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "MonetizationPurchase_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "MonetizationPurchase_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "MonetizationPurchase_platform_productId_fkey" FOREIGN KEY ("platform", "productId") REFERENCES "StoreProduct"("platform", "id") ON DELETE RESTRICT ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "MonetizationPurchase_platform_transactionId_key" ON "MonetizationPurchase"("platform", "transactionId");
CREATE INDEX "MonetizationPurchase_playerId_createdAt_idx" ON "MonetizationPurchase"("playerId", "createdAt");
CREATE INDEX "MonetizationPurchase_playerId_productId_status_idx" ON "MonetizationPurchase"("playerId", "productId", "status");

CREATE TABLE "MonetizationEntitlement" (
  "id" UUID NOT NULL,
  "playerId" UUID NOT NULL,
  "entitlementId" VARCHAR(128) NOT NULL,
  "productId" VARCHAR(128) NOT NULL,
  "transactionId" VARCHAR(256) NOT NULL,
  "grantedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "revokedAt" TIMESTAMP(3),
  CONSTRAINT "MonetizationEntitlement_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "MonetizationEntitlement_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "MonetizationEntitlement_playerId_entitlementId_transactionId_key" ON "MonetizationEntitlement"("playerId", "entitlementId", "transactionId");
CREATE INDEX "MonetizationEntitlement_playerId_entitlementId_revokedAt_idx" ON "MonetizationEntitlement"("playerId", "entitlementId", "revokedAt");

CREATE TABLE "StorePurchaseVerification" (
  "id" UUID NOT NULL,
  "platform" VARCHAR(16) NOT NULL,
  "transactionId" VARCHAR(256) NOT NULL,
  "status" VARCHAR(16) NOT NULL,
  "errorCode" VARCHAR(64),
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "StorePurchaseVerification_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "StorePurchaseVerification_platform_transactionId_createdAt_idx" ON "StorePurchaseVerification"("platform", "transactionId", "createdAt");

CREATE TABLE "StoreNotification" (
  "id" UUID NOT NULL,
  "platform" VARCHAR(16) NOT NULL,
  "notificationId" VARCHAR(256) NOT NULL,
  "notificationType" VARCHAR(64) NOT NULL,
  "status" VARCHAR(16) NOT NULL DEFAULT 'RECEIVED',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "processedAt" TIMESTAMP(3),
  CONSTRAINT "StoreNotification_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "StoreNotification_platform_notificationId_key" ON "StoreNotification"("platform", "notificationId");
CREATE INDEX "StoreNotification_platform_createdAt_idx" ON "StoreNotification"("platform", "createdAt");

CREATE TABLE "RewardedAdGrant" (
  "id" UUID NOT NULL,
  "playerId" UUID NOT NULL,
  "requestId" VARCHAR(128) NOT NULL,
  "placementId" VARCHAR(64) NOT NULL,
  "rewardType" VARCHAR(32) NOT NULL,
  "rewardAmount" INTEGER NOT NULL,
  "providerTransactionId" VARCHAR(128),
  "status" VARCHAR(16) NOT NULL DEFAULT 'PENDING',
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "grantedAt" TIMESTAMP(3),
  CONSTRAINT "RewardedAdGrant_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "RewardedAdGrant_playerId_fkey" FOREIGN KEY ("playerId") REFERENCES "Player"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "RewardedAdGrant_requestId_key" ON "RewardedAdGrant"("requestId");
CREATE UNIQUE INDEX "RewardedAdGrant_providerTransactionId_key" ON "RewardedAdGrant"("providerTransactionId");
CREATE INDEX "RewardedAdGrant_playerId_createdAt_idx" ON "RewardedAdGrant"("playerId", "createdAt");

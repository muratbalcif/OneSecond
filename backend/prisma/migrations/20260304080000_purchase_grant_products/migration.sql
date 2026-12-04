-- Additive seed: enable Reflex Rush IAP products for server-side grants.
INSERT INTO "StoreProduct" ("id", "platform", "productType", "enabled", "catalogVersion", "createdAt", "updatedAt") VALUES
('onesecond_remove_ads', 'android', 'NON_CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_premium_themes', 'android', 'NON_CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_premium_cosmetics', 'android', 'NON_CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_supporter_pack', 'android', 'NON_CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_coins_500', 'android', 'CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_coins_1500', 'android', 'CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_coins_4000', 'android', 'CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
('onesecond_coins_10000', 'android', 'CONSUMABLE', true, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
ON CONFLICT ("id") DO UPDATE SET
  "platform" = EXCLUDED."platform",
  "productType" = EXCLUDED."productType",
  "enabled" = true,
  "updatedAt" = CURRENT_TIMESTAMP;

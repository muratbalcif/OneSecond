-- Additive: older clients leave it null.
ALTER TABLE "AnalyticsEvent" ADD COLUMN "configVersion" INTEGER;

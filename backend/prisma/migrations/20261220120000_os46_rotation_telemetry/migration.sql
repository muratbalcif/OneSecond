-- OS-46 rotation telemetry on minigame_selected (additive, nullable; older clients leave them empty).
ALTER TABLE "AnalyticsEvent" ADD COLUMN "fingerprint" INTEGER, ADD COLUMN "relaxed" VARCHAR(16), ADD COLUMN "rejected" INTEGER;

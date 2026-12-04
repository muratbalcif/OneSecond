-- OS-20.1: distinguish match vs abandon rating ledger rows.
ALTER TABLE "RankedRatingEvent"
  ADD COLUMN IF NOT EXISTS "eventKind" VARCHAR(24) NOT NULL DEFAULT 'match';

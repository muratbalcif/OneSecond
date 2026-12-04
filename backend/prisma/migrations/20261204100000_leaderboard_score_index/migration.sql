-- Additive covering index for competitive leaderboard best-score scans.
CREATE INDEX IF NOT EXISTS "CompetitiveScore_partition_score_idx"
ON "CompetitiveScore"("partition", "score");

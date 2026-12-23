# Daily challenges

Daily challenges reuse GameController and RoundController. A challenge pins a UTC date, duration, accessibility capabilities, generator version and ruleset version at launch. It resolves ten rounds at a fixed difficulty, awarding one point per success and continuing after misses. Normal mode records, adaptive difficulty and modifiers are excluded. Replaying the same configuration produces the same task sequence and seeds. A generation failure stops the challenge without a completion reward.

## Deterministic generation

The partition identifier follows `daily:2026-11-29:v1:3000:one_handed:r2`. The capability variant also captures multitouch and color-only allowances. Ruleset 2 draws from every registered game that fits the capability and duration (ruleset 1 used a fixed list of 19), then orders candidates by their string IDs. Each one-based round slot has independent SHA-256 derivations using `:game` and `:seed` suffixes. The first eight digest bytes form a big-endian seed with the sign bit cleared. The game seed chooses an unplayed eligible candidate by index. Only when the eligible pool has been exhausted does the generator refill it.

Changes to the daily catalog, game rules or generation require a new daily ruleset or generator version to preserve record partitions. Scores and completion rewards remain local. Scores are stored per partition and the reward ledger tracks completion by UTC date.

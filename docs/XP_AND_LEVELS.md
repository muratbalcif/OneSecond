# XP and levels

Progression reads authoritative controller resolution events after competitive scoring. It owns its own XP, profile and reward ledger. Competitive scores, settings, timing and records continue to use the gameplay engine.

| Source | XP |
| --- | --- |
| Correct competitive round | 5 |
| Eligible competitive completion | 20 |
| Correct Zen practice round | 2, up to 25 rewarded rounds per UTC day |
| First daily challenge completion per UTC date | 150 |
| Weekly challenge reward | 500 |
| Daily mission | 50–200 |
| Weekly mission | 200–750 |
| Achievement | 50–1000 |

A competitive run can award 10, 25, 75, 150 or 300 XP once per respective streak milestone at 5, 10, 25, 50 or 100 correct rounds. Failed and skipped rounds have no direct XP reward. A completion needs an explicit engine completion, at least one resolved round and 250 ms of active round time. A restart or abandonment has no completion bonus. Daily challenges use their own completion reward, and normal competitive round XP does not apply to those replays.

Level 1 starts at zero XP. Advancing from level *L* costs 100 + 25 × (*L* − 1) + 5 × (*L* − 1)². The threshold for a given level is the sum of preceding advancement costs. Level is derived from total XP and can jump several levels in one event. Players keep excess XP beyond level 100. Total XP saturates at the largest integer exactly representable in the JSON number format used by Godot.

Progression values live in [the progression rules resource](../data/progression/progression_rules.tres). Existing thresholds remain stable if a later release extends the level cap.

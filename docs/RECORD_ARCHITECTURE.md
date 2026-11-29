# Record architecture

Profiles live in `user://profile.json`. Schema 3 stores a validated competitive record for each combination of ruleset, mode, duration and category when applicable. Scores are nonnegative integers. A new score replaces an existing score only when it is strictly higher. Invalid mode IDs, unrecognized categories, unsupported durations, invalid scores and unknown rulesets cannot create records.

| Mode | Record partition | Durations |
|---|---|---|
| Classic | Mode and duration | 1–5 seconds |
| Survival | Mode and duration | 1–5 seconds |
| Marathon | Mode and duration | 1–5 seconds |
| Zen | Practice only | Untimed |
| Extreme | Mode and duration | 1 second |
| Category Master | Mode, registered category and duration | 1–5 seconds |

All current competitive modes use ruleset 1. The record key `1:competitive:category_master:logic:3000`, for example, identifies the 3-second Logic record. Adaptive Classic and Zen remain practice partitions in local statistics. Neither can write a competitive record.

## Migration and saving

Version 1 migrates its single high score into Classic at 1000 ms. Version 2 migrates all five Classic duration scores and any valid records written by the earlier mode implementation. Settings, existing performance data and unrelated profile fields are retained. Version 3 keeps a Classic duration mirror for consumers of the preceding field, with validated competitive records as the canonical source. Loading an already migrated profile does not rewrite it.

Writes serialize to a sibling temporary file and rename it over the destination. Corrupt JSON is quarantined so the game can continue with defaults. A profile containing a newer schema version is left read-only. During play a new competitive score updates the in-memory store. Disk persistence occurs at session exit or when the app backgrounds.

## Local statistics

Mode-specific aggregates track runs, successes and failures, lives consumed, elapsed session time, difficulty, streak, reaction statistics, the latest end reason and practiced categories. Statistics remain separate by mode, applicable category, duration and practice status. A legacy aggregate cannot reveal how older runs were played, so migration keeps it under its original Classic history without inventing more detailed data.

Rolling performance keeps at most 20 relevant samples per duration within each validated partition. Untimed practice has a separate validated elapsed-time range for saved samples. All metrics remain on the device.

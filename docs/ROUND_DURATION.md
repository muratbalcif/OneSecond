# Round duration

Select a duration on the main menu before pressing Play.

| Active budget | Menu label | Türkçe |
|---:|---|---|
| 1000 ms | 1s · Extreme | 1 sn · Ekstrem |
| 2000 ms | 2s · Hard | 2 sn · Zor |
| 3000 ms | 3s · Normal | 3 sn · Normal |
| 4000 ms | 4s · Relaxed | 4 sn · Rahat |
| 5000 ms | 5s · Easy | 5 sn · Kolay |

The default is 1000 ms. `RoundDuration` accepts only the five supported numeric values. A new `GameSession` captures an immutable `RunConfigurationSnapshot` and supplies its duration to every `MiniGameContext`. Play Again copies the completed run's snapshot. Returning to the main menu allows a different choice for the next run. Countdown, memory preview and result feedback are separate.

The controller schedules its deadline using integer microseconds on the monotonic clock. It rejects ordinary gameplay input at expiry and freezes the budget during suspension. Don't Tap evaluates its no-input result at the selected deadline. Flash Target and Rule Switch retain short cues, the hold window retains its interaction pace, and Dodge and Gravity cap their internal motion schedules. Perfect Timing scales its track traversal to the selected duration and caps the absolute width of the success window.

## Profile migration and records

Schema version 2 adds `preferences.round_duration_ms` and the five keys `1000`, `2000`, `3000`, `4000`, and `5000` under `high_scores_by_duration`. Migration places the version 1 score into `1000`, initializes the other records to zero, preserves unrelated fields and preferences, and atomically persists the migrated profile. Invalid durations fall back to 1000 ms and invalid scores to zero. Corrupt files are quarantined. Unknown future versions remain read-only.

Classic records are compared and updated only within the active duration. Adaptive Practice displays its own run summary and leaves Classic records alone.

## Compatibility matrix

All 30 base IDs listed in the [microgame catalog](MINIGAME_CATALOG.md) support all five active budgets within their eligible difficulty levels. The test runner mounts and starts each eligible game/duration/level combination in a dedicated process. Multitouch capability is enabled for this matrix so its entries are exercised. [Testing](TESTING.md)

OS-08 makes duration a mode constraint. Classic, Survival, Marathon and Category Master support all five durations. Extreme uses 1000 ms. Zen disables its ordinary deadline and retains supported intrinsic mechanics. [Mode matrix](GAME_MODES.md)

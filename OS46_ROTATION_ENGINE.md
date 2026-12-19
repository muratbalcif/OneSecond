# OS46 Rotation Engine

Code: `core/mini_game_selector.gd`, `core/rotation_history.gd`, wired in `core/game_controller.gd` and `ui/gameplay_screen.gd`.

## Selection

1. Start from the pool allowed by level, duration, mode, accessibility settings and the published live config. The engine never adds a game to it.
2. Narrow the pool, in this order. A rule that would leave nothing is skipped and its name is reported.

| Order | Rule | Reported when it gives way |
|---|---|---|
| 1 | Not one of the last 10 games | `small_pool` (pools of 10 or fewer block two thirds of themselves) |
| 2 | No third game in a row from one category | `family` |
| 3 | Not the mechanic just played | `mechanic` |

3. Draw one game by weight: time since last shown, how little its category was shown in the last 24 picks, how rare its mechanic was, times shown today, the profile preference (x1.5) and the live weight.

There are three passes and one draw, so selection cannot loop. Each pick has a 0-100 diversity score.

## Question fingerprints

`BaseMiniGame.fingerprint()` hashes the generated question without screen layout. A question among the last 200 is generated again, up to four times; then it is accepted. At most three failed generations lead to a fallback game.

## Memory across sessions

The history is stored in the profile under `game_rotation` with its own `schema_version` (1): last 10 games and mechanics, 24 categories, 200 fingerprints, last-seen counters and 14 days of daily exposure. The profile version stays 6. Data from a newer app version is returned untouched; damaged data is ignored.

Practice with one chosen game does not count as exposure. Daily, Ranked, Duels and Quick Match do not use this engine; their sequences stay fixed or server-controlled.

## Result

Same condition for both: 8-round runs, level-1 pool, 1-second rounds.

| | Before | After |
|---|---|---|
| Games available | 8 | 20 |
| Rounds repeating a game from the last 10, across runs | 3,316 of 8,000 (41%) | 0 of 1,000 |

The improvement comes from both the larger pool and the saved history.

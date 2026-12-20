# OS46 Test Report

Run on macOS, 20 December 2026, uncommitted working tree.

| Suite | Result |
|---|---|
| Godot `./tests/run.sh` (editor import run separately) | 79 suites pass, 1 fails (existing issue 1) |
| Backend unit tests | 123 pass |
| Backend end-to-end, real PostgreSQL and Redis | 60 pass, 1 fails (existing issue 2) |
| MZG Studio type check, lint, browser tests | clean; 80 pass (desktop and mobile) |

## Failures that predate this work

1. Smoke: "unaffordable offers explain the SC shortfall". Fails the same way on the last commit without these changes.
2. `economy.e2e.cjs`: expects the old bundle price (3850, now 2820). The file and the economy code are untouched by OS46.

## New tests

| Test | Covers |
|---|---|
| `tests/os46_games.gd` | 1,000 seeds per new game, all levels and durations, EN and TR; real touches win and lose correctly on 120 seeds; touch size; same seed gives the same question for all 83 games; largest text; word lists; competitive catalogs contain no new game |
| `tests/os46_rotation.gd` | 1,000 picks in each of 70 level, duration and mode configurations; pools of 1-13 games; fairness; profiles; save, restart, newer and damaged data; 40 controller sessions |
| `tests/os45_library.gd` (extended) | Categories, paging, favourites, visible names, difficulty levels |
| Backend tests (extended) | Telemetry validation, diversity calculation, catalog match with the game |
| MZG Studio browser test | Diversity tab on desktop and mobile, with and without data |

Existing checks updated: catalog counts 58 to 83; the "no category three in a row" check now uses the new player categories; layout tests ignore the new Hard-only minimum.

## Problems found and fixed while testing

- Tracked discs passed over standing discs, which made `multi_tracker` unfair. They now never touch.
- Game names were invisible on library cards.
- A help sheet would have opened for most new games during a first run. It now opens only for the seven whose rule needs it.

## Not tested

- Android and iOS devices: touch feel, performance, small screens and the new games at 1-second rounds.
- Turkish words were reviewed by hand, English words against the macOS dictionary.
- Whether the new games are fun and well balanced for each age group; that needs players.

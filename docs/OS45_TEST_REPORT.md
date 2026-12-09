# OS45 — Test report (2026-12-09)

## Godot (`./tests/run.sh`, headless)

**73 suites pass, 2 fail.** Both failures predate OS45:
- `os12_monetization_service`: 2 wallet reconciliation checks, from the wallet change in `cac2f3a`.
- `match_setup`: all 25 checks pass, but the suite fails on the `Could not resolve external class member "RULES"`
  parse error in `progression_screen.gd` when a competition scene loads.

OS45 suites:
- `os45_difficulty`:
  - Tier defaults and the level mapping.
  - Disabled games and empty pools.
  - 2,000 picks with no repeat within five games and no category three in a row.
  - One-game pools.
  - Gradual unlocks.
- `os45_games`, per new game (16):
  - 1,000 seeds across every reachable tier, each with exactly one valid solution.
  - Seed determinism.
  - 120 seeds of real input: correct play succeeds and a wrong tap fails with the game's reason.
  - Plus: timeout of an unfinished multi-step round, bounded path generation, and the competitive and Daily guards.
- `os45_library`:
  - EN and TR names for all 58 games.
  - Registry-based count, filters, search, empty state and detail sheet.
  - Single-game practice: Zen only, no records, unlock-level floor.
  - Tutorial tracking per game and version.

Catalog-wide suites now cover 58 games:
- Matrix: every eligible game × duration × level.
- Stress: 1,200 rounds.
- Layouts on 11 screen sizes in EN and TR, including 16:9 phones.
- HUD, help and selection determinism.

## Backend

- `npm test`: 113 of 113 pass.
- New tests: catalog ids, categories, unlock levels and min durations match `game_rules.tres`;
  OS45 metadata; `DURATION_BELOW_MINIMUM`.

## MZG Studio

`tsc --noEmit` and eslint pass for the changed files. The Playwright suite was **not** run.

## Device

- Android debug build installed on a Samsung SM-A536E (Galaxy A53). The app launches and the home screen renders.
- The new games, library and tutorials were **not** played on the device.
- No iOS test.

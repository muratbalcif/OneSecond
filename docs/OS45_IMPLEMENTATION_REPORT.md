# OS45 — Implementation report

## Catalog

The catalog grew from 42 to **58** registered games: **16 new**, plus 4 proposals that already existed
(`reverse_swipe`, `moving_target`, `rule_switch`, `shadow_match`). Those 4 were not changed in this pass.
`precision_stop` uses a new mechanic: a variable-speed needle on a dial with a shrinking arc.
It is not a copy of `stop_the_bar`. Details are in `OS45_GAME_CATALOG.md` and `OS45_DIFFICULTY_MATRIX.md`.

| Implementation | Games |
|---|---|
| `minigames/advanced_choice.gd` (one answer, drawn reference) | math_chain, symbol_decoder, missing_pattern, double_rule, logic_grid, visual_trap, color_conflict_pro, rotating_shapes |
| `minigames/memory_sequence.gd` (multi-step grid, separate preview) | memory_grid, path_memory, reverse_memory, number_hunt |
| `minigames/advanced_motion.gd` (lanes, time-based motion) | fake_target, target_sequence, dual_focus, precision_stop |

Each game:
- Generates its challenge constructively from the seed, so there is no open-ended retrying.
- Validates that exactly one solution exists.
- Uses the existing round controller for timeout, pause, cancel and cleanup, plus the shared HUD, help and feedback.

The proposed `memory_grid`, `path_memory` and similar games are new grid games. The existing memory games are unchanged.

## Phases

- **A:** Difficulty tiers (Easy, Normal, Hard, Expert) and per-game metadata on `MiniGameDefinition`.
  The selector avoids the last five games and blocks a third game in a row from one category.
- **B and C:** The 16 games, with English and Turkish prompts, names and help examples.
- **D:** Gradual unlocks (levels 3–5) and catalog weights in selection. Adaptive difficulty was already in place.
- **E:** Game library (search, 9 filters, detail sheet, tier picker), single-game practice in untimed Zen
  (no records, RP or verified rewards), and first-encounter tutorials for OS45 games.
  Tutorials are stored per game id and tutorial version in the existing preferences map, so no profile migration is needed.
- **F:** Backend live-config catalog (58 ids, minimum durations, catalog version `os45-1`, OS45 read-only metadata,
  `DURATION_BELOW_MINIMUM` validation). The MZG Studio Mini Games drawer shows the new fields.
  Draft, publish, rollback, RBAC and audit reuse the existing system.
- **G:** Competitive guards and regression (see `OS45_COMPETITIVE_COMPATIBILITY.md` and `OS45_TEST_REPORT.md`).

## Not done / limitations

- **Statistics:** no per-game statistics screen. Existing per-run analytics (`minigame_help`, round events) cover the new games.
- **Tiers:** the tier is derived from the round difficulty. There is no separate per-player tier setting outside practice.
- **Preview pauses:** the memory-game preview runs on the wall clock (same known limit as `count_flashes`),
  so a pause during the preview does not freeze it.
- **Mode restrictions:** the `modes` metadata on definitions is not used by modes yet. Mode restrictions come from the live config.
- **Testing:** no Android or iOS device test was run. The Studio Playwright suite was not run;
  only typecheck and lint passed.

## Deployment

- Backend: build and deploy the API, which ships the new catalog ids. No database migration is needed.
- Studio: deploy the admin app.
- Game: ship a client build. Older clients ignore overrides for games they do not have.
- Nothing has been deployed.

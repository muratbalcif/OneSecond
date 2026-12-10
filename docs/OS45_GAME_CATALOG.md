# OS45 — Game catalog audit (Phase A)

Counted from `data/game_rules.tres` on 2026-12-08: **42 registered mini-games**.

| Category | Count | Games |
|---|---|---|
| reflex | 9 | catch_falling, dodge_obstacle, double_tap, escape_gap, hold_release, moving_target, multi_touch, perfect_timing, stop_the_bar |
| attention | 8 | arrow_hunt, color_conflict, count_objects, dont_tap, flash_target, rule_switch, sort_left_right, word_color_match |
| logic | 7 | biggest_number, even_odd, mirror_match, missing_number, missing_piece, quick_math, true_false |
| memory | 6 | color_memory, count_flashes, find_pair, number_memory, sequence_tap, which_changed |
| direction | 5 | drag_to_target, follow_the_eyes, gravity_switch, reverse_swipe, swipe_direction |
| shape | 4 | largest_shape, odd_shape, shadow_match, smallest_shape |
| color | 2 | color_choice, opposite_color_side |
| reaction | 1 | tap_target |

The server-side competitive catalog (`backend/src/competitive-runs/catalog.ts`) is a separate set of 10 games and is unchanged.

## OS45 proposals against the existing catalog

| Proposed ID | Status |
|---|---|
| reverse_swipe, moving_target, rule_switch, shadow_match | Already exist. Improve with Hard/Expert parameters instead of duplicating them. |
| precision_stop | Overlaps `stop_the_bar` / `perfect_timing`. Needs a different mechanic (for example a variable-speed indicator with a shrinking zone) to count as new. |
| double_rule, memory_grid, fake_target, color_conflict_pro, math_chain, missing_pattern, rotating_shapes, reverse_memory, number_hunt, dual_focus, path_memory, visual_trap, symbol_decoder, target_sequence, logic_grid | New. Not implemented yet. |

## Phase A — done

- `MiniGameDefinition` gains OS45 metadata: `Tier` (EASY/NORMAL/HARD/EXPERT), `supported_tiers`, `recommended_duration_ms`, `interaction_steps`, `modes`, `competitive` (default false), `selection_weight`, `enabled`, plus `supports()` and `tier_for_level()` (configurable thresholds 6 / 21 / 31; never below the player's baseline). The defaults keep every existing resource valid with no edits.
- `MiniGameRegistry.eligible` skips disabled games.
- `MiniGameSelector` avoids the last five games when the pool allows, never picks a third game in a row from one category, and falls back safely on small pools. Every filter is bounded.
- Tests: `tests/os45_difficulty.gd` (2000-pick diversity run, small and empty pools, tier mapping).

## Not done (Phases B–G)

New games, mechanical tier parameters inside each game, tutorials and practice, game library, admin/backend catalog, competitive integration, and the other four OS45 reports.

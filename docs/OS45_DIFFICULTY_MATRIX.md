# OS45 — Difficulty matrix

Round difficulty (1–10) maps to a mechanical tier with `MiniGameDefinition.tier_for_difficulty`:
1–3 **Easy**, 4–6 **Normal**, 7–8 **Hard**, 9–10 **Expert**. Response time (1–5 s) is separate; a game is only
eligible when the chosen duration is at least its `minimum_duration_ms`. Competitive timers are never extended.

## Progression (local modes)

- Score thresholds → level 1–10 (`DifficultyManager`, unchanged).
- `AdaptiveDifficultyController` (existing) adjusts the level by at most ±1 per round, only after two
  consistent observations, using success rate, per-category rate and normalised reaction time. It runs only for
  personalised local runs; Daily, Ranked, Duels and Quick Match never use it.
- OS45 games unlock gradually: level 3 (5 games), level 4 (7), level 5 (4). None appear at levels 1–2.
- Selection: last five games are avoided while the pool allows, never three games in a row from one category,
  catalog `selection_weight` (100 = neutral), `enabled` respected. Bounded; small and empty pools are safe.

## Per-game parameters

| Game | Unlock | Min duration | Easy | Normal | Hard | Expert |
|---|---|---|---|---|---|---|
| math_chain | 4 | 3 s | 2 steps, + − | 3 steps, + − × | 3 steps, negatives | 4 steps, negatives |
| symbol_decoder | 4 | 3 s | 2 symbols, a+b | 3 symbols, ± | 3 symbols, 4 terms | 4 symbols, 4 terms |
| missing_pattern | 3 | 2 s | shape period 2 | shape period 3 | shape 2 + colour 3 | shape 3 + colour 2 |
| double_rule | 3 | 2 s | colour + shape | distractors share a trait | + size rule | + size, 6 options |
| logic_grid | 5 | 3 s | A and not B | shape and not colour | (A or B) and not C | three NOT conditions |
| visual_trap | 3 | 1 s | 4 items, +36 % | 4 items, +24 % | 6 items, +17 % | 6 items, +12 % |
| memory_grid | 3 | 2 s | 3×3, 3 cells | 3×3, 4 | 4×4, 5 | 4×4, 6 |
| path_memory | 4 | 3 s | 3×3, path 3 | 3×3, 4 | 4×4, 5 | 4×4, 6 |
| reverse_memory | 4 | 3 s | 2×2, 3 steps | 3×3, 4 | 3×3, 5 | 3×3, 6 |
| number_hunt | 3 | 3 s | 4 numbers ↑ | 5 numbers ↑ | 5 with gaps ↑ | 6 with gaps ↓ |
| color_conflict_pro | 4 | 2 s | word / ink | word / ink + background | ask any of 3 | 4 attributes |
| rotating_shapes | 4 | 2 s | other pieces | one mirror | mirrors only | pentominoes, mirrors |
| fake_target | 4 | 1 s | 3 objects | 4, ring decoys | 5, mixed decoys | 6, mixed decoys |
| target_sequence | 5 | 2 s | 2 numbers | 3 | 3 + 1 decoy | 4 + 2 decoys |
| dual_focus | 5 | 3 s | 2 balls, wide gap | narrower gap | + 1 decoy | + 2 decoys, close lights |
| precision_stop | 5 | 2 s | 0.48 rad zone | 0.40, wobble | 0.34 | 0.30, fastest |

Movement speed for the moving games rises by tier (0.22 → 0.48 sweeps per second). The memory games light
cells only during the preview phase; the round timer starts after the preview.

# Microgame catalog

Classic rounds use a 1000 ms active budget. Difficulty starts at 1, increases every five points, and caps at 5. Definitions accept levels through 10 for compatibility with the configurable manager. The seeded selector excludes the previous game when another eligible game exists.

| # | Stable ID | Category | Input | Rule and success | Invalid input | Minimum level | Localization keys |
|---|---|---|---|---|---|---:|---|
| 01 | `tap_target` | reaction | Tap | Tap the centered target. Click or Space works on desktop. | A press outside the target is ignored. | 1 | `TARGET_TAP` |
| 02 | `color_choice` | color | Tap | Match the prompt to one of four labeled colors. | A wrong cell fails. | 2 | `CHOOSE_COLOR`, `COLOR_RED`, `COLOR_GREEN`, `COLOR_BLUE`, `COLOR_YELLOW`, `ROUND_WRONG_CHOICE` |
| 03 | `largest_shape` | shape | Tap | Pick the largest circle. | A wrong cell fails. | 2 | `CHOOSE_LARGEST`, `ROUND_WRONG_CHOICE` |
| 04 | `odd_shape` | shape | Tap | Pick the square among the circles. | A wrong cell fails. | 2 | `CHOOSE_ODD`, `ROUND_WRONG_CHOICE` |
| 05 | `smallest_shape` | shape | Tap | Pick the smallest of four clearly separated circle sizes. | A wrong cell fails. | 2 | `CHOOSE_SMALLEST`, `ROUND_WRONG_CHOICE` |
| 06 | `swipe_direction` | direction | Swipe | Swipe in the arrow's direction. Mouse dragging and arrow keys work on desktop. | A valid swipe in another direction fails. Short or diagonal gestures are ignored. | 2 | `SWIPE_DIRECTION`, `DIRECTION_UP`, `DIRECTION_DOWN`, `DIRECTION_LEFT`, `DIRECTION_RIGHT`, `ROUND_WRONG_DIRECTION` |
| 07 | `reverse_swipe` | direction | Swipe | Swipe opposite the arrow. The outlined ring and localized prompt announce the reversal during countdown. | A valid swipe in another direction fails. Short or diagonal gestures are ignored. | 4 | `SWIPE_OPPOSITE`, the four `DIRECTION_*` keys, `ROUND_WRONG_DIRECTION` |
| 08 | `moving_target` | reflex | Tap | Catch the circle as it moves along a seeded path. Speed increases with difficulty. | A press in the arena outside the circle fails. | 3 | `CATCH_TARGET`, `ROUND_MISSED_TARGET` |
| 09 | `perfect_timing` | reflex | Tap | Tap the arena while the indicator is inside the outlined, striped zone. Higher difficulty narrows the window. | A press in the arena outside the zone's time window fails. | 3 | `PERFECT_TIMING`, `ROUND_BAD_TIMING` |
| 10 | `missing_number` | logic | Tap | Choose the missing term in a four-number arithmetic progression. Steps start at 1–2 and reach 4 at level 5. | A wrong cell fails. | 3 | `FIND_MISSING_NUMBER`, `ROUND_WRONG_CHOICE` |

Every game fails on the shared `ROUND_TIMEOUT` deadline. Tests cover scene preparation, same-seed reproduction, countdown isolation, suspension, input deduplication, successful settlement, wrong or ignored input, deadline rejection, and stale scene release for each ID. Game-specific checks cover unique shape extremes and choice outcomes, four-direction swipe recognition and contact ownership, moving target bounds, timing zone reachability, and missing-number validity across 1,000 seeds. [Testing](TESTING.md)

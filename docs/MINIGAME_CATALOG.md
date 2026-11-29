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
| 11 | `color_memory` | memory | Tap | Memorize the labeled color and symbol during preview. Choose it once the reference disappears. | A wrong choice fails. | 3 | `REMEMBER_COLOR`, `COLOR_*`, `ROUND_WRONG_CHOICE` |
| 12 | `number_memory` | memory | Tap | Memorize a number and select it after preview. Level 5 introduces two-digit numbers. | A wrong choice fails. | 3 | `REMEMBER_NUMBER`, `ROUND_WRONG_CHOICE` |
| 13 | `dont_tap` | attention | Tap | Leave the arena untouched through the active deadline. The slash symbol communicates the rule. | An active arena press before expiry fails. | 2 | `DONT_TAP`, `ROUND_FORBIDDEN_TAP` |
| 14 | `double_tap` | reflex | Tap | Complete two separate press-and-release cycles inside the 2× target. | A press outside the target in the arena fails. | 2 | `TAP_TWICE`, `ROUND_WRONG_CHOICE` |
| 15 | `color_conflict` | attention | Tap | Match the ink color of the color word. The always-available accessible variant matches the separate shape to the shape on a choice card. | A wrong choice fails. | 4 | `CHOOSE_TEXT_COLOR`, `INK_SYMBOL_HINT`, `COLOR_*`, `ROUND_WRONG_CHOICE` |
| 16 | `quick_math` | logic | Tap | Pick the result of addition or nonnegative subtraction. Level 5 adds small multiplication. | A wrong choice fails. | 3 | `QUICK_MATH`, `ROUND_WRONG_CHOICE` |
| 17 | `count_objects` | attention | Tap | Count the separate objects above the choices. The range grows from 2–5 to 2–8. | A wrong choice fails. | 2 | `COUNT_OBJECTS`, `ROUND_WRONG_CHOICE` |
| 18 | `find_pair` | memory | Tap | Select the two matching shapes. The first correct selection is outlined and marked. | A nonmatching selection fails. Pressing the same matching tile again is ignored. | 3 | `FIND_PAIR`, `ROUND_WRONG_PAIR` |
| 19 | `arrow_hunt` | attention | Tap | Pick the single differently oriented arrow. Levels 3–5 use 2×2, 3×2, and 3×3 grids respectively. | A wrong choice fails. | 3 | `FIND_DIFFERENT_ARROW`, `ROUND_WRONG_CHOICE` |
| 20 | `escape_gap` | reflex | Tap | Choose the open lane. The ball moves through it during result feedback. | Choosing a blocked lane fails. | 3 | `FIND_SAFE_GAP`, `ROUND_WRONG_LANE` |

The shared deadline fails ordinary games with `ROUND_TIMEOUT`. Don't Tap succeeds when the active deadline expires with no valid arena press. The memory games use a 1100 ms preview and the same 1000 ms active budget as Classic's other games.

All definitions are tested for registry validity, scene construction, deterministic behavior, correct and incorrect inputs, deadline outcome, duplicate protection, and disposal. Procedural definitions are exercised across 1,000 seeds each. Focused tests cover preview hiding, multi-contact ownership, correct shape and arrow uniqueness, target bounds, object spacing, math answers, and Escape Gap feedback cleanup. [Testing](TESTING.md)

# Microgame catalog

Every listed base microgame supports 1000, 2000, 3000, 4000, and 5000 ms. Difficulty starts at 1 and follows the shared ten-level threshold resource. The seeded selector excludes the previous game when another eligible game exists.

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
| 21 | `hold_release` | reflex | Hold and release | Press the target and release when the hand reaches the marked arc. | Early and late releases fail. Leaving the arena cancels the hold. | 3 | `HOLD_RELEASE`, `ROUND_EARLY_RELEASE`, `ROUND_LATE_RELEASE` |
| 22 | `drag_to_target` | direction | Drag | Release the marked object in its matching destination. | The crossed destination fails. A drop outside both destinations resets the object. | 2 | `DRAG_TO_TARGET`, `ROUND_WRONG_DROP` |
| 23 | `dodge_obstacle` | reflex | Swipe | Swipe horizontally into the adjacent lane outlined as safe. | A blocked lane, collision, or invalid direction fails. | 3 | `DODGE_OBSTACLE`, `ROUND_COLLISION`, `ROUND_WRONG_DIRECTION` |
| 24 | `multi_touch` | reflex | Multitouch | Hold one touch on each marked target simultaneously. Enable it by turning off One-handed play. Desktop testing uses A+L. | An invalid combination fails. Leaving a target clears that contact. | 3 | `TOUCH_BOTH_TARGETS`, `SETTINGS_ONE_HANDED`, `ROUND_WRONG_TOUCH` |
| 25 | `sequence_tap` | memory | Tap | Press the numbered targets in order. Level 5 uses three numbers. | An out-of-order press fails. A completed tile cannot count twice. | 3 | `TAP_IN_ORDER`, `ROUND_WRONG_SEQUENCE` |
| 26 | `mirror_match` | logic | Tap | Select the reflected asymmetric pattern. The axis is marked and level 5 can use either axis. | A wrong choice fails. | 3 | `FIND_MIRROR_IMAGE`, `ROUND_WRONG_CHOICE` |
| 27 | `missing_piece` | logic | Tap | Complete the alternating pattern with the unique matching piece. | A wrong choice fails. | 3 | `FIND_MISSING_PIECE`, `ROUND_WRONG_CHOICE` |
| 28 | `gravity_switch` | direction | Tap | Wait when the ball points to the marked safe endpoint. Otherwise tap once to reverse it. | Reaching the crossed obstacle fails. | 4 | `GUIDE_BALL`, `GRAVITY_REVERSE_HINT`, `ROUND_COLLISION` |
| 29 | `flash_target` | attention | Tap | Wait for the single fade-in, then hit the target. | An early arena tap or a miss fails. | 2 | `WAIT_THEN_TAP`, `ROUND_EARLY_TAP`, `ROUND_MISSED_TARGET` |
| 30 | `rule_switch` | attention | Tap | Wait for the new rule, then choose the unique shape or size that matches it. | An early arena tap or a wrong final choice fails. | 5 | `FOLLOW_NEW_RULE`, `RULE_*`, `ROUND_EARLY_TAP`, `ROUND_WRONG_RULE` |


Every entry uses the `FAILURE` deadline policy and `ROUND_TIMEOUT` except game 13, which uses `SUCCESS_IF_UNTOUCHED`. Don't Tap succeeds when the active deadline expires with no valid arena press. The memory games use a 1100 ms preview and the active budget selected for the rest of the run.

All definitions are tested for registry validity, scene construction, deterministic behavior, correct and incorrect inputs, deadline outcome, duplicate protection, and disposal. Procedural definitions are exercised across 1,000 seeds each. Focused tests cover preview hiding, multi-contact ownership, correct shape and arrow uniqueness, target bounds, object spacing, math answers, and Escape Gap feedback cleanup. [Testing](TESTING.md)


The catalog uses text, marked regions, geometry, and symbols for its primary cues. Color Choice and Color Memory pair colors with text. Color Conflict offers symbol matching, and Moving Target, Perfect Timing, Dodge, Gravity, and Flash mark actionable regions with outlines, shapes, or stripes. Multitouch is the only challenge requiring simultaneous contacts and it is excluded when One-handed play is on.

The OS-04.2 suites add tests for hold timing and ownership, drag offset and return, dodge and gravity collisions, multitouch overlap, sequence order, unique reflections and pieces, flash delay, and rule switch timing. The five-size bilingual layout harness covers all 30 games.

The eligible game/duration/level matrix runs in a dedicated headless process. [Round duration](ROUND_DURATION.md)

The OS-06 playfield shares an instruction hierarchy, non-interactive arena decoration and choice spacing. Tap Target uses the common instruction position. Reduced motion skips Escape Gap’s decorative finish animation. Every game retains its existing rules and input.

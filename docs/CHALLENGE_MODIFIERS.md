# Challenge modifiers

Classic has 30 standalone entries. A compatible eligible entry can receive one modifier. A seeded roll selects a modifier on one in four eligible attempts. The roll uses a separate seed stream so it leaves the base selector and round seed reproducible.

| Modifier | Eligible base games | Minimum level | Minimum active duration | Effect |
| --- | --- | ---: | ---: | --- |
| Reverse Rule | `swipe_direction` | 6 | 1 s | The countdown asks for a swipe opposite the displayed direction. |
| Additional Distractor | `quick_math` | 7 | 2 s | Two unique wrong answers extend the four-option grid to six. Ordinary arithmetic distractors are also closer from level 5. |
| Mirror Layout | `largest_shape`, `smallest_shape` | 6 | 1 s | Each row is reflected. The hit areas and drawing share the reflected coordinates. |
| Movement | `moving_target` | 7 | 2 s | The existing trajectory moves faster. The target still fits inside the playable area at every point. |
| Memory Preview | `odd_shape` | 6 | 1 s | A shape is shown for at least 1100 ms during countdown. During play it is hidden and exactly one choice matches it. |
| Dual Condition | `color_choice` | 8 | 2 s | Choose the named color-and-shape pair. Each criterion matches two options and their intersection matches one. Color labels support players who distinguish colors through text. |

A modifier definition declares the base IDs, input type, and feasibility gates. The validator checks those gates before countdown and runs each challenge's preparation checks. Failed generation is retried with derived seeds within a fixed budget, then falls back to an unmodified validated challenge. A modifier leaves the selected active duration unchanged.

The focused modifier tests generate each combination for 1,000 seeds. They compare repeat generations, check duration and level gates, reject incompatible metadata, verify unique answers and target bounds, and exercise the preview-to-play handoff.

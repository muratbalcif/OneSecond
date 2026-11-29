# Game feel

Presentation listens to authoritative round state and accepted progress. It uses monotonic presentation tokens so a queued cue for a previous round cannot play in a new round. The coordinator offers immediate visual events with a single deferred audio and haptic slot. Failure and timeout beat level, warning and UI cues. A milestone substitutes its sound for the normal success cue while retaining exactly one round-success event. Level-up uses the existing ready interval. Game results select either a new-record cue or a game-over cue and consume the run token once.

| Effect | Presentation |
|---|---|
| Button | Inner outline compresses over 60 ms and releases over 100 ms. The button stays in place. |
| Scene entrance | 130 ms non-interactive fade with a short decorative accent outside gameplay. |
| Ready and Go | State-row text with short cue, using existing round phases. |
| Valid hit and progress | Local ripple or small burst. Keyboard and no-input success fall back to the center. |
| Failure and timeout | Outline and reason-specific symbol. Optional short decorative shake. Timeout uses a clock symbol. |
| Score | Authoritative number updates immediately with one brief emphasis tween. |
| Streak and level | Localized feedback at existing milestones and difficulty increases. |
| Record | Gold static result with one bounded burst and distinct audio for a strict qualifying record. |

The effect layer is input-transparent. Three visual slots hold up to 64 particles total. Effects end in roughly 120–340 ms and pause/scene changes cancel them. Reduced Motion and Minimal remove nonessential motion and particles while keeping text, symbols and timing. Enhanced remains within the same fixed budget. The effect system never awards points, resolves rounds or modifies the 1–5 second deadlines. Untimed Zen retains its existing behavior.

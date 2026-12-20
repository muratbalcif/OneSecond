# OS46 Age and Accessibility Report

## Difficulty levels (replaced the age profiles before release)

Offered once on the first run and later in Settings > Game settings > Difficulty. The app asks for no age and makes no health or cognitive claims.

| Level | Round time | Practice level | Games that appear more often (1.5x weight) |
|---|---|---|---|
| Easy | 5 s | 2 | 31: one step, unlock early, nothing moves |
| Medium (default) | 3 s | 5 | None: even mix |
| Hard | 2 s | 7 | 29: memory, logic, math and attention |
| Expert | 1 s | 9 | 28: advanced games that fit one second |

- The level is read from the round time, so the two cannot disagree. A 4 s round shows as Custom.
- It never changes text size, contrast or motion and never hides a game.
- Records are kept per round time. Competitive rules are unaffected.

In 1,000 picks at level 6 the suited games rose from 380 to 427 (Easy), 399 to 445 (Hard) and 437 to 479 (Expert).

## Accessibility

| Need | Support |
|---|---|
| Text and button size | New: standard, large (115%), largest (130%) for instructions and answers |
| Contrast, motion, sound, vibration, one hand | Existing settings, unchanged |
| Colour vision | New games always pair colour with shape, position or text |
| Touch size | Smallest answer in a new game is 140 units at the hardest level on a 1080-wide layout, about 47 dp; 180 or more at first level |
| Moving objects, colour use | Shown on each game's detail sheet |

At the largest text size every answer of all 83 games stays on screen without overlap, including on the shortest supported layout.

## Not done

- Ads do not depend on the level. Child-directed ad treatment, and any store listing aimed at children, needs a separate policy decision.
- Menu text does not follow the new size setting; only round content does.
- The answer size at the hardest level of `spot_difference` and `hidden_objects` is just under the 48 dp Android guideline.
- Screen-reader play of the mini-games was not tested.

# Difficulty engine

Classic uses score thresholds from the `DifficultyManager` resource. The default thresholds apply to every duration. Malformed thresholds fall back to the validated defaults.

| Level | Minimum score |
|---|---:|
| 1 | 0 |
| 2 | 5 |
| 3 | 15 |
| 4 | 30 |
| 5 | 50 |
| 6 | 75 |
| 7 | 100 |
| 8 | 150 |
| 9 | 200 |
| 10 | 300 |

Microgame definitions determine which levels are eligible. The effective level also informs challenge generation, including movement speed, timing tolerance, pattern size, distractors, sequence length and modifier eligibility. Each game keeps its mechanics within tested bounds. Countdown preparation and feedback remain separate from the chosen active duration.

## Adaptive Practice

Classic uses the shared score thresholds and seeded selection for record fairness. Players can opt into Adaptive Practice in Settings. Practice uses the rolling profile for the selected duration and can adjust difficulty by at most one level relative to the baseline. Each practice transition moves at most one effective level. Practice runs have their own result summary and leave the Classic records alone.

The adaptive controller waits for eight samples. If at least four samples exist for the recent category, it blends that category's success rate with the overall rate. An upward proposal requires at least 88% successes and a mean normalized reaction no greater than 62% of the applicable window. A downward proposal requires 45% success or less. Existing positive adjustments hold at 74% success or greater, and negative adjustments hold below 60%. Two consecutive proposals are needed to change the adjustment, and a reversal passes through zero. The controller runs between rounds and leaves the selected duration unchanged.

## Weighted selection

The selector filters by level, selected duration, accessibility and input capability. Eligible games receive positive weights based on the last five choices and categories, and become more likely with each eligible opportunity missed. After three times the current candidate pool size in missed opportunities, the most overdue candidate gets priority. The previous game is excluded when another eligible game exists. Practice can add a small category weighting based on the relevant profile. A reproducible seed, identical settings, an identical profile and the same play history produce the same sequence.

If generated content cannot pass validation, the controller tries derived seeds, then the unmodified game, then the eligible Tap Target fallback. Selection returns no game when there is no valid capability-compatible candidate.

## Streaks

Streaks trigger localized milestones at 5, 10, 25, 50 and 100 consecutive successes. They appear during the existing success feedback phase. Every success still awards one point.

Extreme offsets the fixed score progression to start at level 5. Category Master stays in the selected category, starting at a compatible level. Zen allows a fixed practice level or adaptive practice; competitive modes do not apply personalized adjustments.

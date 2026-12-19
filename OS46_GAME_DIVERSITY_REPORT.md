# OS46 Game Diversity Report

83 playable games (58 existing, 25 new), 66 mechanics, 8 categories. See `OS46_CATALOG_AUDIT.md` for the list.

## Simulation

Each row is 1,000 picks per configuration in 8-round sessions, with the history saved and loaded between picks.

| Configuration | Pool sizes | Repeat within 10 | Same mechanic twice | Category three in a row |
|---|---|---|---|---|
| Casual: 5 durations x 5 levels | 20-81 | 0 | 0 | 0 |
| Classic, Survival, Marathon: 9 each | 20-82 | 0 | 0 | 0 |
| Zen: 9 | 16-36 | 0 | 0 | 0 |
| Extreme: 9 | 20-62 | 0 | 0 | 0 |

Every game in every pool was selected at least once.

**Fairness** (81 games, 1,000 picks, 12.3 expected each): least 8, most 21. By category: attention 184, reflex 167, memory 128, math 120, coordination 118, spatial 107, logic 97, language 79.

**Real controller sessions**: 40 sessions of 5 rounds gave no repeated game within 10 rounds and 196 of 200 different questions. The four repeats were `tap_target`, which has one fixed question.

## Challenge variation

Each new game produced at least 100 different questions in 1,000 seeds, with no invalid one. Four existing games have a single question by design: `tap_target`, `double_tap`, `dont_tap`, `multi_touch`. A few other existing games have fewer than ten (for example `swipe_direction` has four), so their questions do repeat.

## Difficulty

Easy, Normal, Hard and Expert change the content (options, steps, memory length, distractors), not the round time. Games that need more time at Hard have a longer minimum there and leave the pool below it.

## Modes

| Mode | Pool |
|---|---|
| Classic, Survival, Marathon, Extreme | Every game that fits the level and duration |
| Zen | 14 existing plus 22 calm new games; timing games stay out |
| Category Master | Unchanged; uses the original record categories |
| Practice | Any game, from the library |
| Daily, Ranked, Duels, Quick Match | Unchanged; no new game |

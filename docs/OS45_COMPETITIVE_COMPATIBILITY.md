# Game availability by mode

All 83 registered games are open to every mode. A game is left out only by one of these explicit rules.

| Mode | Games | Left out by |
|---|---|---|
| Classic, Survival, Marathon | 83 | Player settings only: one-handed (Multi Touch), colour accessibility (Color Conflict Pro), and the round length a game needs |
| Category Master | 83 across the categories | The chosen category |
| Zen | 81 | `ModePolicy.UNTIMED_INCOMPATIBLE`: won by letting the round timer run out, and Zen has none |
| Extreme | 62 | Rounds are fixed at 1 s; games whose `minimum_duration_ms` is longer cannot be solved |
| Local Daily | 83 | As Classic. Ruleset `r2` |
| Ranked, Duels, Quick Match, AI Battle, online Daily | 76 | `RankedCatalog.INCOMPATIBLE`: Multi Touch (matches use the one-handed rules), Color Conflict Pro (colour-only, opt-in per player), five word games (words follow each player's app language) |

Duels and Quick Match also drop games that need longer than the chosen round length. Live `minigames` configuration
can still switch a game off for local modes; that is an operator decision, not a code restriction.

## Same questions for both players

- The server seed decides ten different games per match, their order, round time and answer code.
- The original ten games keep their catalog payloads. The other 66 (`FULL_ROWS`, same list in `catalog.ts` and
  `ranked_catalog.gd`, append only) are drawn by their ordinary scene from the round's challenge digest, so both devices build
  the same question. Level comes from the match difficulty; Ranked and Daily play at Normal.
- The device sends the expected code for a win and another code for a miss. The server checks order, digest, code, timing and score.
  It cannot see the drawn question, so a modified client could claim a win, exactly as with the shape and colour games before.

## Activation

`FULL_GAME_CATALOG_FROM=YYYY-MM-DD` (UTC) on the server; empty keeps the original ten. Set it only after the app version with
this catalog is out: older apps cannot draw the new games. Each run, duel and AI session stores its catalog (`3`), so matches
created before the day are graded with the old one. Offline AI Battle uses the full catalog right away.

Tests: `tests/game_availability.gd`, `backend/test/full-catalog.test.cjs`.

# OS45 — Competitive compatibility

**Decision: none of the 16 OS45 games are enabled in competitive play.** They are local-only until the backend has
validators for their evidence and client compatibility tests pass, as the brief requires.

| Surface | Game source | OS45 games | Enforced by |
|---|---|---|---|
| Ranked, Duels, Quick Match, AI matches | Server catalog `backend/src/competitive-runs/catalog.ts` (10 games, versioned) | No | Server generates seeds and rounds; client `RankedCatalog.supports()` rejects unknown ids; `ChallengeSolvabilityValidator` refuses to mount them in a competitive round |
| Daily Challenge | `DailyChallenge.RULESET_GAMES` whitelist | No | Whitelist; sequence unchanged by the larger catalog |
| Classic, Survival, Marathon, Zen, Extreme, Category Master, Practice | Local registry `data/game_rules.tres` | Yes, unlocked at levels 3–5 | `ModePolicy`, `MiniGameRegistry.eligible`, live `minigames` config |

Unchanged:
- Server-authoritative scoring, seeds, match rules (difficulty and 1–5 s round time) and the Normal + 3 s default.
- Matchmaking only pairs identical rulesets, and AI matches never grant RP.
- Active matches and season records are untouched. No schema or migration changes in Phase G.

Studio shows `competitive: false` and the catalog version (`os45-1`) for every game. There is no control to change that.

## Enabling a game competitively later

1. Add a deterministic server generator and an evidence validator in `catalog.ts`, mirrored in `RankedCatalog`.
2. Bump `RANKED_CATALOG_VERSION`; older clients are rejected by the existing version check.
3. Add golden parity tests (seed → identical rounds on server and client), like `tests/match_setup.gd`.
4. Only then set `competitive` and add the game to the match-rules pools.

Tests: `tests/os45_games.gd` (`_competitive_guards`) and the backend `os43-admin` catalog tests.

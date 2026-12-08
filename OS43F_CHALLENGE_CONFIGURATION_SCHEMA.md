# OS-43F.1 managed challenge configuration

Create and edit accept `{ "definition": { ... }, "reason": "..." }`. Editing replaces the full draft and creates a new immutable revision. A duplicate copies rules and kind and requires a new title and window.

```json
{
  "kind": "DAILY",
  "title": "Reaction Trial",
  "starts_at": "2027-01-08T00:00:00Z",
  "ends_at": "2027-01-09T00:00:00Z",
  "rules": {
    "template": "REACTION_TRIAL",
    "difficulty": "STANDARD",
    "rounds": 6,
    "duration_ms": 2000,
    "min_correct": 4,
    "attempt_limit": 1,
    "participant_limit": 1000,
    "min_ranked_matches": 0,
    "min_client_version": "2.0.0",
    "sc": 25,
    "cosmetics": []
  }
}
```

| Field | Constraint |
|---|---|
| `kind` | DAILY, WEEKLY, SPECIAL_EVENT, SEASON_MISSION |
| `title` | 1–100 characters after trimming |
| `starts_at`, `ends_at` | UTC ISO timestamps, increasing, at most 92 days apart. Scheduling requires a future start. |
| `template` | CATALOG_SPRINT (full signed catalog, 10 × 3000 ms, 5 correct) or REACTION_TRIAL (tap, inhibition, swipe, 6 × 2000 ms, 4 correct) |
| `games` | Optional unique nonempty subset of signed ranked mini-game IDs |
| `difficulty`, `duration_ms` | STANDARD (1500–3000 ms) or EXPERT (1500–2000 ms) |
| `rounds`, `min_correct` | 3–20 rounds, qualifying correct count from 1 through round count |
| `attempt_limit`, `participant_limit` | 1–5 official starts per player, 1–10,000 distinct official entrants |
| `min_ranked_matches` | 0–200, uses the relevant season’s verified match count when linked |
| `season_id` | UUID required for SEASON_MISSION. Linked challenges must fit inside a scheduled or active season. Eligible players need a rating row for that season. |
| `min_client_version` | Required numeric MAJOR.MINOR.PATCH, up to three digits per component |
| `sc`, `cosmetics` | 0–1000 SC, up to five unique, enabled zero-price season reward cosmetics |

An unstarted draft or scheduled item can be cancelled. Same-kind official windows cannot overlap, with SPECIAL_EVENT permitted to overlap. Existing competition reconciliation advances scheduled and active rows; elapsed scheduled windows complete without opening. Archived definitions and revisions remain available for inspection.

Compatible clients list active entries through `GET /api/v1/challenges/managed` and start via authenticated `POST /api/v1/competitive-runs/managed/{id}/start` with `client_version`, a stable `idempotency_key` (8–96 ASCII letters, digits, underscores or dashes), and optional `practice`. Use the returned signed competitive ticket and existing begin, chunk, submit and abandon requests. The server creates and persists an official seed per immutable revision. Practice has a separate seed and earns no official reward. An accepted official run qualifies at the configured score; at most one grant per player and challenge is queued. The existing wallet and cosmetic entitlement tables record grants.

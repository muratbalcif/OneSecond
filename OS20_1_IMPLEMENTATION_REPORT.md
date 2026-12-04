# OS-20.1 — Ranked Play Hardening & Multi-Minigame Support

## Summary

Ranked Play now uses **catalog / ruleset version 2** with **10 deterministically server-validated mini-games**, per-game competitive durations, abandonment protection with idempotent RP ledger events, and migration order aligned to production (`20261130130000_purchase_grant_products`). Production was **not** deployed and feature flags were **not** changed.

## 1. Ranked mini-game catalog

| Registry ID | Input | Duration | Min reaction | Validation |
|---|---|---|---|---|
| `tap_target` | tap | 2000 ms | 80 ms | geometry + timing |
| `color_choice` | choice 0–3 | 2500 ms | 120 ms | expected index |
| `odd_shape` | choice 0–3 | 2500 ms | 140 ms | expected index |
| `largest_shape` | choice 0–3 | 2500 ms | 140 ms | expected index |
| `smallest_shape` | choice 0–3 | 2500 ms | 140 ms | expected index |
| `missing_number` | choice 0–3 | 3000 ms | 160 ms | expected + labels |
| `swipe_direction` | swipe 0–3 | 2000 ms | 100 ms | expected direction |
| `quick_math` | choice 0–3 | 3000 ms | 180 ms | expected + expression |
| `color_conflict` | choice 0–3 | 2500 ms | 160 ms | expected index |
| `dont_tap` | none | 2000 ms | 0 | hold until deadline |

- Round order: SHA-256 seed shuffle of all 10 IDs (one of each per match).
- Session envelope: `duration_ms = 3000` (client/backend ruleset gate); per-round timers use contract `duration_ms`.
- Shared sources: `backend/src/competitive-runs/catalog.ts` ↔ `core/online/ranked_catalog.gd`.
- Contracts unfinished for memory / continuous physics games were **not** added.

### Validation contract (all catalog games)

1. Deterministic seed → `rankedChallenge(seed, round_id)`
2. Server-generated challenge + `challenge_digest`
3. Expected answer (or hold / hit geometry)
4. Input encoding validation (`tap` xy / `choice|swipe` x∈0..3 y=0 / `none` empty)
5. Reaction-time bounds + impossible timing → `suspicious` / `REVIEW_REQUIRED`
6. Score = count of validated successes over exactly 10 rounds
7. Difficulty normalization via per-game duration + min reaction
8. Evidence: digest, outcome, pauses, elapsed consistency

## 2. Abandonment protection

Statuses used on `CompetitiveRun.status` (compatible string field):

| Status | Meaning |
|---|---|
| `PENDING` / CREATED | Ticket issued, match not begun |
| `STARTED` | `POST .../begin` |
| `ACCEPTED` / COMPLETED+VERIFIED | Accepted verified submission |
| `REJECTED` | Failed validation |
| `REVIEW_REQUIRED` | Suspicious timing cluster |
| `ABANDONED` | Cancel / leave / network |
| `EXPIRED` | Past ticket TTL |

Rules:

- Cancel while `PENDING`: **no RP loss**
- `player_exit` after `STARTED`: **−15 RP**, `RankedRatingEvent.eventKind = abandon`, unique on `competitiveRunId` (idempotent)
- `network`: mark abandoned with `resumable` + `grace_until` (10 minutes); chunk/submit allowed during grace; **no penalty** if completed in grace
- `server_error`: abandon **without** RP penalty
- `EXPIRED` never-started / unfinished: **no penalty**

Endpoints: `POST /competitive-runs/:id/begin`, `POST /competitive-runs/:id/abandon`.

## 3. Migration ordering

Canonical repo order (matches production rename):

1. `20261130090000_online_foundation`
2. `20261130091000_competition_rewards`
3. `20261130110000_cosmetics_economy`
4. `20261130120000_monetization_foundation`
5. `20261130130000_purchase_grant_products` ← production-aligned (old `20260304080000_*` **absent**)
6. `20261204100000_leaderboard_score_index`
7. `20261204120000_ranked_rating`
8. `20261204140000_ranked_event_kind`

Isolated checks (`backend/test/migration-fresh.sh`):

- Fresh DB: all 8 migrations applied successfully
- Second deploy (upgrade/no-op): no pending migrations

No applied migration files were rewritten. Production DB was not touched.

## 4. Ranked security

Covered:

- Per-game deterministic validation
- Invalid answer / digest rejection
- Invalid geometry rejection
- Impossible timing → suspicious / review
- Duplicate evidence digests / submission idempotency
- Ticket HMAC ownership
- Replay protection via ticket status + idempotency keys
- Serializable RP updates + unique event per run
- Abandonment penalty idempotency
- Suspicious score review (`REVIEW_REQUIRED`)

**Limitation (documented):** server validation cannot cryptographically prove a human performed the inputs; it verifies consistency with the issued challenge, timing envelopes, and anti-replay ledger rules.

## 5. Tests

| Suite | Result |
|---|---|
| `backend` unit (`npm test`) | **22/22 pass** |
| Isolated PostgreSQL e2e (`test/run-isolated.sh`) | **5/5 pass** (incl. multi-game abandon/recovery) |
| Fresh/upgrade migrations | **pass** |
| Godot `tests/os20_1_ranked.gd` | **54/54 pass** |
| Godot OS-19 / OS-20 scripts | included in `./tests/run.sh` |

New/updated coverage: multi-minigame ranked run, deterministic challenges, per-game validation/duration, invalid answer rejection, abandoned match, connection recovery, expired ticket, duplicate penalty, migration order, leaderboard RP cache invalidation path.

## 6. Deployment (docs only — not executed)

Production uses Docker Compose (not systemd / host npm).

```bash
cd /opt/reflexrush/infra/production
bash deploy.sh --apply
```

- Host port: **3601**
- API: `https://reflexrush-api.mzgstudio.com/api/v1`
- Do **not** flip `FEATURE_RANKED_PLAY` / auth / leaderboard flags in this change set

## 7. Client wiring

- Ticket parse accepts ruleset/generator **v2**, session **3000 ms**, embedded round challenges
- Ranked dashboard requests catalog v2
- `RankedChallenge` UI: tap / choice / swipe / don’t-tap
- `OnlineService.begin_ranked` / `abandon_ranked` + submit ruleset 2
- Leave match → intentional abandon; unexpected exit → network grace

## 8. Known limitations

- Discrete choice encoding for shape/color games validates the **issued expected index**, not a full visual parity proof of Godot RNG layouts
- Network vs intentional quit cannot always be distinguished; grace + controlled −15 are deliberate tradeoffs
- Memory / continuous-control mini-games remain outside the ranked catalog until portable contracts exist

# OS-20 — Ranked Play & Competitive Ranking System

## 1. Executive Summary

OS-20 adds server-authoritative Ranked Play on top of the existing competitive ticket pipeline and OS-19 Competition Hub.

- New `ranked` mode: **10 fixed rounds**, ruleset duration **2000 ms** (ignores local duration settings)
- **RankedRating** + **RankedRatingEvent** ledger with 7 leagues and deterministic RP formula v1
- Ranked Dashboard / prep / gameplay / verified result UX wired to production API contracts
- RP leaderboards (`board=rp`) alongside existing score boards
- Ads suppressed during ranked sessions; abandoned/expired tickets grant **no RP**

## 2. Existing Infrastructure Analysis

### Reused

| Area | Status |
|------|--------|
| Competitive tickets / HMAC / evidence / submit | Extended for `mode_id=ranked` |
| CompetitiveScore + score leaderboards | Unchanged for score boards |
| Redis partition cache invalidation | Also invalidates `ranked-rp` |
| Firebase AuthGuard | All `/ranked/*` private endpoints |
| OnlineService queue/retry | Full receipt payloads retained for result UI |
| Competition Hub + bottom nav | Hub shows live league/RP |

### Not duplicated

No second ticket service, validator, or score table. Match identity remains `CompetitiveRun`.

## 3. Implemented Features

- Ranked Dashboard (league badge, RP, progress, stats, history, CTA)
- Match prep → server ticket → countdown → 10 rounds → submit → result
- Server RP calculation + promotion/demotion
- Ranked history API
- League + ruleset configuration APIs
- Global/Country RP leaderboards with pagination + cache
- Hub Ranked CTA fully functional when `FEATURE_RANKED_PLAY` is on
- Banner/interstitial suppression for ranked
- EN/TR localization

## 4. Architecture

```
Competition Hub → Ranked Dashboard → Prep
       ↓
POST /competitive-runs/start (mode_id=ranked, duration forced 2000)
       ↓
Ranked gameplay (tap_target × 10, seed from ticket)
       ↓
queue_ranked → evidence/submit (idempotent)
       ↓
ACCEPTED → CompetitiveScore + RankedRating (+ Event) in one TX
       ↓
Invalidate score partition cache + ranked-rp cache
       ↓
Ranked Result (animated RP / promotion)
```

## 5. Changed Files

### Backend

- `backend/prisma/competition.prisma`, `schema.prisma`
- `backend/prisma/migrations/20261204120000_ranked_rating/`
- `backend/src/ranked/leagues.ts`, `rating.service.ts`, `ranked.controller.ts`
- `backend/src/competitive-runs/rules.ts`, `competition.service.ts`, `competition.controller.ts`, `competition.module.ts`
- `backend/src/leaderboards/leaderboards.dto.ts`, `leaderboards.service.ts`
- `backend/test/ranked.test.cjs`, `competition.e2e.cjs`

### Godot

- `ui/competition/ranked_dashboard_screen.gd`, `ranked_result_screen.gd`, `ranked_league_badge.gd`
- `ui/competition/competition_hub_screen.gd`, `leaderboard_screen.gd`
- `ui/online/ranked_screen.gd`, `online_screen.gd`
- `core/online/ranked_ticket.gd`
- `services/scene_router.gd`, `online/online_service.gd`
- `services/monetization/*` (ranked ad suppression)
- `scenes/ranked_dashboard.tscn`, `ranked_result.tscn`
- `i18n/en.po`, `i18n/tr.po`
- `tests/os20_ranked.gd`, `tests/run.sh`, `tests/ui_redesign.gd`
- `docs/COMPETITIVE_VALIDATION.md`

## 6. API Endpoints

| Method | Path | Notes |
|--------|------|-------|
| GET | `/api/v1/ranked/me` | Profile, RP, league, progress, stats |
| GET | `/api/v1/ranked/history` | Recent rating events |
| GET | `/api/v1/ranked/leagues` | League table |
| GET | `/api/v1/ranked/ruleset` | Duration, rounds, catalog |
| POST | `/api/v1/competitive-runs/start` | Accepts `mode_id=ranked` |
| POST | `/api/v1/competitive-runs/:id/evidence` | Unchanged |
| POST | `/api/v1/competitive-runs/:id/submit` | Receipt includes `rating` for ranked |
| GET | `/api/v1/competitive-runs/:id/status` | Unchanged |
| GET | `/api/v1/leaderboards?board=rp` | RP board (all_time only) |
| GET | `/api/v1/leaderboards?board=score&mode_id=ranked&duration_ms=2000` | Ranked score board |

## 7. Database Changes

Additive migration `20261204120000_ranked_rating`:

- `RankedRating` (1:1 player) — RP, league, aggregates, best score
- `RankedRatingEvent` — unique on `competitiveRunId` (idempotent RP)

No edits to previously applied migration SQL files.

## 8. RP Calculation Formula (v1)

Deterministic inputs from **server-validated** rounds only:

1. Base delta by correct count (0–10): `-35 … +42` (bands match OS-20 targets)
2. Reaction adjustment using `avg_success_reaction_ms / duration_ms` (+6 / +3 / −3)
3. Timeout penalty: `−min(5, timeouts)`
4. League scaling: gains harder at higher leagues; losses slightly harsher at higher leagues
5. Floor: `new_rating = max(0, current + scaled_delta)`

Formula version stored on each `RankedRatingEvent`.

## 9. League Configuration

| League | Min RP | Max RP |
|--------|-------:|-------:|
| Bronze | 0 | 499 |
| Silver | 500 | 999 |
| Gold | 1000 | 1749 |
| Platinum | 1750 | 2499 |
| Diamond | 2500 | 3499 |
| Master | 3500 | 4999 |
| Legend | 5000 | ∞ |

Served from `GET /ranked/leagues` / embedded in `/ranked/me`. Client does not hardcode thresholds for authoritative display (keys map to server IDs).

## 10. Competitive Security

- HMAC ticket, expiry, single-use, player binding
- Replay / digest chain / duplicate idempotency
- Server recomputes score; client final_score must match
- Suspicious sub-40ms all-success → `REVIEW_REQUIRED` (no RP / no public score)
- Rate limits on start / evidence / submit
- Rating event unique on run id

## 11. Security Limitations

Server validates geometry + timing evidence for `tap_target` only. It cannot prove human input. Synthesized legal taps can still pass. Multi-microgame ranked catalogs require per-game deterministic contracts before eligibility expansion.

## 12. UI Screens

| Screen | Path |
|--------|------|
| Ranked Dashboard | `res://scenes/ranked_dashboard.tscn` |
| Ranked Gameplay | `res://scenes/ranked.tscn` |
| Ranked Result | `res://scenes/ranked_result.tscn` |
| Competition Hub (updated) | `res://scenes/competition.tscn` |
| Leaderboards (score + RP) | `res://scenes/competition_leaderboards.tscn` |

## 13. Feature Flags

Respects backend `/config`. **Do not auto-flip production.**

Required for Ranked:

- `FEATURE_ONLINE_AUTH=true`
- `FEATURE_RANKED_PLAY=true`

Recommended with boards:

- `FEATURE_GLOBAL_LEADERBOARDS=true`
- `FEATURE_COUNTRY_LEADERBOARDS=true`

Untouched: Friends, Duels, Online Daily, Seasons.

## 14. Test Results

| Suite | Result |
|-------|--------|
| `backend` `npm test` | **18/18 pass** (includes RP formula, leagues, ranked rules) |
| `tests/os20_ranked.gd` | **18/18 pass** |
| `backend/test/run-isolated.sh` | **Blocked** by pre-existing migration order: `20260304080000_purchase_grant_products` inserts into `StoreProduct` before `20261130120000_monetization_foundation` creates the table on a fresh DB. Not modified (additive-only / no rewrite of applied migrations). Production DBs that already applied migrations in deploy order are unaffected. |

## 15. Regression Results

- Local modes / wallet / cosmetics / IAP code paths not altered except ad placement denylists adding `ranked`
- OS-19 score leaderboards remain default `board=score`
- Cloud sync / friends / duels / seasons flags untouched

## 16. Production Deployment Commands

Do **not** auto-deploy. Suggested:

```bash
cd /opt/reflexrush/infra/production   # or deploy path
git pull
cd ../../backend                      # adjust
npm ci
npx prisma migrate deploy --schema prisma
npm run build
# Enable after health check (systemd/env):
# FEATURE_ONLINE_AUTH=true
# FEATURE_RANKED_PLAY=true
# FEATURE_GLOBAL_LEADERBOARDS=true
# FEATURE_COUNTRY_LEADERBOARDS=true
sudo systemctl restart reflexrush-api
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/config | jq .features
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/health/ready
```

Host API port remains **3601** behind the existing reverse proxy.

## 17. Known Limitations

- Ranked microgame catalog v1 is **`tap_target` only** (only validated competitive contract)
- Pull-to-refresh remains button-based
- Isolated e2e bootstrap fails on empty DB due to historical migration ordering (see §14)
- Abandoned/expired tickets: no RP (by design); no soft loss for disconnect mid-match unless a completed submission is verified
- Season framing intentionally omitted until OS-24

## 18. OS-21 Online Daily Challenges Preparation

- Daily competitive mode + `/challenges/daily` already exist
- Hub Daily module remains feature-gated
- Next: polish Online Daily UX, distinct partitions from ladder RP, and daily leaderboard surfacing without conflating RankedRating

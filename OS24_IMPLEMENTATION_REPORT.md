# OS-24 — Seasons, Seasonal Leaderboards & Season Rewards

## 1. Executive Summary

Competitive seasons are production-ready on the existing `CompetitiveSeason` / `SeasonReward` surface (no duplicate domain). Ranked Play tickets bind to an active season; verified matches update both `RankedRating` and `SeasonPlayerRating` once via the shared ledger. Soft reset (`floor(prev * 0.60)`), finalization jobs, SC + cosmetic grants, Global/Country/Friends season boards, Competition Hub integration, Season Dashboard UI, EN/TR copy, additive migration, unit + isolated Postgres E2E, and Godot checks are complete. **Production was not deployed; `FEATURE_SEASONS` was not flipped; no live season was auto-started on migrate.**

## 2. Existing Infrastructure Analysis

Reused:

- `CompetitiveSeason`, `SeasonReward`, `/seasons*` routes (replaced stub controller)
- OS-20 `RankedRating` + `RankedRatingEvent` (extended with optional `seasonId`)
- League thresholds / RP formula (`leagues.ts`)
- Competitive ticket issue / submit / abandon
- Leaderboard cache + friends/block privacy filters
- Wallet `CurrencyTransaction`, `CosmeticEntitlement`, `PlayerEntitlement`
- `SocialNotification` dedupe
- Competition Hub season card slot + league badges
- Admin flag on authenticated player for ops endpoints
- Feature policy (`FEATURE_SEASONS` already listed)

Extended (not duplicated):

- Season lifecycle statuses, seasonal rating table, finalization job
- Ticket `season_id` binding + boundary-safe late submission handling
- Season RP leaderboard from `SeasonPlayerRating`
- Auto grant + acknowledge (legacy `/claim` aliases acknowledge)

## 3. Implemented Features

- Season lifecycle: DRAFT → SCHEDULED → ACTIVE → FINALIZING → COMPLETED → ARCHIVED (+ CANCELLED)
- Single active/finalizing season guard (DB + service)
- 30s reconcile job + lazy reconcile on read APIs
- First-season carry-over of seasonless RP; later seasons soft-reset lazily
- Ranked match/abandon events tagged with season; daily/duels never write season RP
- Season Global / Country / Friends leaderboards with deterministic ties
- Final league rewards (SC + cosmetics), min 10 verified matches, non-cumulative SC
- Idempotent grant + acknowledge; FAILED retry admin path
- Season history + me/rewards endpoints
- Admin create/schedule/activate/finalize/archive/status/retry
- Internal CLI `ops-seasons.js`
- Season Dashboard (overview / board / rewards / history)
- Hub + Ranked Dashboard + Ranked Result season cues
- EN/TR localization

## 4. Architecture

```
Godot Season Dashboard / Competition Hub / Ranked
        │ Firebase Bearer
        ▼
SeasonsController ── SeasonsService
        │                  ├─ lifecycle + reconcile
        │                  ├─ SeasonPlayerRating / SeasonReward
        │                  ├─ wallet + cosmetics + SocialNotification
        │                  └─ LeaderboardService.seasonBoard
        ▼
CompetitionService.issue (binds season_id on ranked tickets)
        │
RankedRatingService.applyAcceptedMatch / applyAbandonPenalty
        │ (single ledger event; season hooks)
        ▼
RankedRating + RankedRatingEvent(+seasonId) + SeasonPlayerRating
```

## 5. Season Lifecycle

| Status | Meaning |
|---|---|
| `DRAFT` | Created; not public as active |
| `SCHEDULED` | Window set; activates at `startsAt` via reconcile/admin |
| `ACTIVE` | Only one allowed with FINALIZING |
| `FINALIZING` | Snapshot ranks, compute eligibility, grant rewards (batched) |
| `COMPLETED` | Immutable finals; boards snapshotted |
| `ARCHIVED` | Ops archive after complete |
| `CANCELLED` | Terminal cancel (schema-supported) |

Legacy `UPCOMING` is mapped to SCHEDULED in public responses. Times are UTC. Migration does **not** create or activate a live season.

## 6. Seasonal Rating

| Field | Source |
|---|---|
| Current season RP / league | `SeasonPlayerRating` (+ live `RankedRating` during ACTIVE) |
| Highest season RP / league | `SeasonPlayerRating.highest*` |
| Lifetime highest RP / league | `RankedRating.highest*` (never cleared by reset) |
| Previous final RP / league | Prior `SeasonPlayerRating.final*` |

`RankedRatingEvent.competitiveRunId` uniqueness prevents double RP for the same run. Daily/duels do not call season match hooks.

## 7. First Season Migration Policy

When the first activated season (`seasonNumber === 1`) initializes a player:

- `initialRating = current RankedRating.ratingPoints` (preserve seasonless progress)
- No soft-reset ledger event
- Lifetime highs unchanged

New players still start at 0 RP. Soft reset applies only when entering a later season with a prior finalized rating.

## 8. Soft Reset Formula

```
new_season_rp = floor(previous_final_rp * 0.60)
```

Versioned in `SEASON_RESET` (`version: 1`, `factor: 0.6`). Applied lazily in `ensurePlayerRatingTx` with `resetApplied` + `eventKind: season_reset` ledger (synthetic competitive run for uniqueness). Idempotent per player/season. Does not touch wallet, cosmetics, achievements, or IAP entitlements.

## 9. Season Boundary Handling

- Ranked ticket config stores `season_id` at issue time when a season is ACTIVE
- After season COMPLETED/ARCHIVED/CANCELLED, late submissions record `season_closed` (0Δ) and do **not** mutate finals or the newer season
- During FINALIZING, updates allowed until the player row is snapshotted (`finalRating != null`)
- New tickets never bind a completed season; seasonless ranked continues when no ACTIVE season

## 10. Season Leaderboards

`LeaderboardService.seasonBoard` / `GET /seasons/:id/leaderboard`:

- Scopes: global, country, friends
- Fields: rank, avatar, frame, display name, country (privacy), level, season RP, league, verified matches
- Tie-break: RP DESC, public_code ASC
- Cache key includes season id; completed seasons use snapshot cache keys
- Blocks + publicProfile rules enforced (including historical queries)

Existing score / daily / seasonless RP boards unchanged (`period=seasonal` + `board=rp` routes into season board when `season_id` present).

## 11. Reward Configuration

| Final League | SC | Cosmetics (catalog v1) |
|---|---:|---|
| Bronze | 100 | `season_01_participant_badge` |
| Silver | 250 | `season_01_silver_badge` |
| Gold | 500 | `season_01_gold_frame` |
| Platinum | 750 | `season_01_platinum_avatar` |
| Diamond | 1000 | `season_01_diamond_title` |
| Master | 1500 | `season_01_master_frame` |
| Legend | 2500 | legend frame + avatar + title |

Min verified ranked matches: **10**. SC is **not** cumulative across lower leagues. Mid-season league progress ≠ final reward until finalization.

## 12. Reward Distribution

- Server finalization creates `SeasonReward` (`NOT_ELIGIBLE` / `PENDING` → `GRANTED` / `FAILED`)
- SC via idempotent `CurrencyTransaction` id `season_reward:{seasonId}:{playerId}:sc`
- Cosmetics via `CosmeticEntitlement` (`unlockPolicy=SEASON_REWARD`, not shop-listed)
- `POST .../rewards/acknowledge` (and legacy `/claim`) only acknowledges — **no second grant**
- Offline players still receive grants; UI shows unacked rewards on next visit
- Admin `POST .../rewards/retry` for FAILED rows

## 13. Cosmetic Integration

Nine season_01 items seeded in migration. IDs stable. Not purchasable (`SEASON_REWARD` / `availabilityPolicy=SEASON`). Remain in inventory after season ends. No competitive advantage beyond cosmetics. Config v1 reuses season_01 catalog rows for later season codes until new assets are seeded.

## 14. Administration

Authenticated admin player (`player.admin`):

- `POST /seasons` create
- `POST /seasons/:id/schedule|activate|finalize|archive`
- `GET /seasons/:id/status`
- `POST /seasons/:id/rewards/retry`

CLI (host after build):

```bash
node dist/seasons/ops-seasons.js create --number 1 --code season_01 \
  --title OS24_SEASON_TITLE_01 --starts 2026-04-01T00:00:00Z
node dist/seasons/ops-seasons.js schedule --id <uuid>
node dist/seasons/ops-seasons.js activate --id <uuid>
node dist/seasons/ops-seasons.js status --id <uuid>
node dist/seasons/ops-seasons.js finalize --id <uuid>
node dist/seasons/ops-seasons.js retry-rewards --id <uuid>
node dist/seasons/ops-seasons.js archive --id <uuid>
```

AuditLog entries for critical ops. Public mobile clients cannot mutate season config without admin.

## 15. API Endpoints

| Method | Path | Notes |
|---|---|---|
| GET | `/seasons` | List |
| GET | `/seasons/current` | Active/finalizing or null (+ rewards preview) |
| GET | `/seasons/:id` | Detail |
| GET | `/seasons/:id/me` | Player season rating/ranks/reward |
| GET | `/seasons/:id/leaderboard` | scope=global\|country\|friends |
| GET | `/seasons/me/history` | Paginated finals |
| GET | `/seasons/me/rewards` | Grant states |
| POST | `/seasons/:id/rewards/acknowledge` | Ack only |
| POST | `/seasons/:id/claim` | Legacy alias → acknowledge |
| POST | `/seasons` + admin ops | Admin only |

Responses include `server_time`. Client-supplied RP/league/reward amounts are ignored.

## 16. Database Changes

Additive migration `20261204200000_seasons_os24`:

- `CompetitiveSeason`: seasonNumber, code, titleKey, descriptionKey, themeConfig, resetConfigVersion, createdAt
- `SeasonPlayerRating`, `SeasonFinalizationJob`
- `SeasonReward` status/final/sc/cosmetics/grant/ack fields
- `RankedRatingEvent.seasonId`
- Season cosmetic catalog inserts

Unique: season number, code, player/season rating, player/season reward, finalization job per season.

## 17. Changed Files

Backend: `seasons/*`, `seasons.controller.ts`, `competition.module.ts`, `competition.service.ts`, `rules.ts`, `ranked/rating.service.ts`, `leaderboards.service.ts`, `challenges.controller.ts` (stub removed), `seed.ts`, prisma schema + migration, `seasons.test.cjs`, `seasons.e2e.cjs`, e2e constructor stubs, `economy.e2e.cjs` catalog count, `migration-order.test.cjs`

Godot: `season_dashboard_screen.gd`, `season_dashboard.tscn`, `scene_router.gd`, hub/ranked dashboard/result screens, `i18n/en.po` + `tr.po`, `tests/os24_seasons.gd`, `tests/run.sh`

## 18. UI Screens

- **Season Dashboard** — hero, league/RP/progress, ranks, rewards, board scopes, history, Ranked CTA
- **Competition Hub** — live season card (no fake countdown when null)
- **Ranked Dashboard** — active season strip + seasons shortcut
- **Ranked Result** — season-bound RP caption
- Start/end: non-blocking status toasts (deduped in-session); no boot-blocking modals

## 19. Security & Privacy

Server-authoritative lifecycle/rating/rewards; Firebase auth; admin gate; ticket season binding; duplicate reset/reward protection; concurrent activation/finalization guards; immutable completed results; audit logs; cache isolation; friends/block privacy; suspicious/closed-season submissions excluded from RP. Client event validation still cannot prove human input (unchanged competitive caveat).

## 20. Feature Flags

| Flag | Role |
|---|---|
| `FEATURE_ONLINE_AUTH` | Prerequisite (gates all features) |
| `FEATURE_RANKED_PLAY` | Required by SeasonsService |
| `FEATURE_SEASONS` | Gates seasons API + UI |
| `FEATURE_GLOBAL/COUNTRY_LEADERBOARDS` | Season board scopes |
| `FEATURE_FRIENDS` | Friends season board |

When `FEATURE_SEASONS=false`: Ranked continues seasonless; season UI shows coming soon / hidden; data retained; re-enable does not double-reset/grant (idempotent keys).

## 21. Test Results

- Backend unit: **37/37** (includes soft reset + reward config + migration order)
- Isolated Postgres E2E: **7/7** (competition, daily, economy, http, ranked-abandon, **seasons**, social-sync)
- Godot `os24_seasons.gd`: **18/18**

Full `./tests/run.sh` not re-executed end-to-end in this session (targeted OS-24 script passed).

## 22. Regression Results

| Area | Result |
|---|---|
| OS-19–23 E2E | Pass in isolated suite |
| Ranked abandon / multi-game | Pass |
| Daily / friends / duels | Pass |
| Economy catalog count | Updated for +9 season cosmetics (129) |
| Wallet / IAP / ads | Untouched policies |

## 23. Deployment Commands

**Do not run from this delivery against production.** When ready:

```bash
cd /opt/reflexrush/infra/production
bash deploy.sh --apply
# after migrate smoke:
FEATURE_SEASONS=true
# requires FEATURE_ONLINE_AUTH + FEATURE_RANKED_PLAY
```

```bash
npx prisma migrate deploy --schema prisma
```

Host API port **3601**. Preserve Dockerfile non-root user. No systemd/host npm. Do not edit production secrets from the agent workspace.

## 24. First Season Activation Commands

Do **not** hardcode production dates in code. After deploy + `FEATURE_SEASONS=true`:

```bash
# Create DRAFT season_01 (Neon Awakening) with explicit UTC window chosen by ops:
node dist/seasons/ops-seasons.js create --number 1 --code season_01 \
  --title OS24_SEASON_TITLE_01 --description OS24_SEASON_DESC_01 \
  --starts <UTC_ISO_Z> --ends <UTC_ISO_Z>

node dist/seasons/ops-seasons.js schedule --id <uuid>
# At go-live (or let reconcile activate when startsAt <= now):
node dist/seasons/ops-seasons.js activate --id <uuid>
node dist/seasons/ops-seasons.js status --id <uuid>
```

Or use admin-authenticated API equivalents. Migration alone never starts a live season.

## 25. Known Limitations

- Season start/end presentation is status-toast level (not full animated modal suite from mock)
- Season-ending-24h notification kind not cron-pushed yet (in-app kinds `SEASON_STARTED` / `SEASON_COMPLETED` / `SEASON_REWARD_GRANTED` wired; `SEASON_ENDING` reserved for OS-25 push)
- No fake FCM/APNs
- Config v1 cosmetics reuse season_01 catalog IDs for later codes until new assets seed
- Full Godot suite not re-run this session
- Client validation still cannot prove human input

## 26. OS-25 Production Release Preparation

- Wire FCM/APNs for `SEASON_ENDING` (24h), `SEASON_STARTED`, `SEASON_COMPLETED`, `SEASON_REWARD_GRANTED` (dedupe keys already stable)
- Production flag flip checklist: AUTH → RANKED → SEASONS; then ops create/schedule/activate season_01
- Optional richer season artwork pipeline + season_02+ cosmetic catalog rows
- Observe finalization batch metrics under real player volume
- Keep monetization free: no RP purchase, no ad RP, no paid season pass in this track

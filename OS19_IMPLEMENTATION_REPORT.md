# OS-19 — Competition Hub & Online Leaderboards

## Existing infrastructure analysis

### Complete

- NestJS competitive ticket/validation pipeline (`backend/src/competitive-runs/`)
- `CompetitiveScore` persistence for server-accepted runs only
- Leaderboard API: `GET /leaderboards`, `/leaderboards/me`, `/leaderboards/near-me`
- Scopes: global / country / friends (feature-flagged)
- Periods: all_time / daily / weekly / monthly / seasonal
- Deterministic tie-break (`RANK` by score, `ROW_NUMBER` by score + `public_code`)
- Cursor pagination (100 rows + `next_cursor`)
- Firebase auth bootstrap + profile country (ISO alpha-2, no GPS)
- Godot `OnlineService` + `ui/online/online_screen.gd` account/social surfaces
- Feature flags: `FEATURE_ONLINE_AUTH`, `FEATURE_GLOBAL_LEADERBOARDS`, `FEATURE_COUNTRY_LEADERBOARDS`, etc.

### Partial (before OS-19)

- Functional but utilitarian leaderboard UI (no podium, sticky self card, competition hub, or nav tab)
- No Redis leaderboard cache / invalidation on score accept
- Leaderboard rows lacked country + level
- Bottom nav pointed Challenges → progression dashboard (no Competition destination)
- Missing EN/TR strings for many `OS10_*` / competition labels

### Out of scope / deferred to later OS tasks

- Ranked Play full UX (ticket start works behind `FEATURE_RANKED_PLAY`, hub CTA gated)
- Friends / Duels / Online Daily / Seasons product completion (hub modules Coming Soon when flags off)
- Fake/seeded public scores (intentionally not added)

## Completed in OS-19

1. **Competition Hub** (`scenes/competition.tscn`) matching neon arcade Rekabet layout: season card, Ranked CTA, 2×2 modules, local challenges link.
2. **Leaderboard screen** (`scenes/competition_leaderboards.tscn`): Global/Country, All Time/Weekly/Daily, mode + duration filters, podium, row meta (rank/avatar/name/country/level/score), sticky self-rank card, pagination, refresh, in-flight dedupe, empty/offline/error/retry.
3. **Main nav**: bottom tab `NAV_COMPETITION` (trophy) → Competition Hub. Local Challenges/Missions remain via home tiles + hub link.
4. **Backend**: Redis versioned cache per partition/scope/period/player; invalidate on accepted competitive score; entries include `country` + `level`; additive `(partition, score)` index.
5. **Localization**: EN + TR for OS-19 + critical OS-10 online keys.
6. **Tests**: `backend/test/leaderboards.test.cjs`, e2e fixtures updated, `tests/os19_competition.gd`.

## Changed files

### Backend

- `backend/src/leaderboards/leaderboards.dto.ts` (new)
- `backend/src/leaderboards/leaderboards.service.ts` (new — query + Redis cache)
- `backend/src/leaderboards/leaderboards.controller.ts` (thin controller)
- `backend/src/competitive-runs/competition.service.ts` (cache invalidation)
- `backend/src/competitive-runs/competition.module.ts`
- `backend/src/challenges/challenges.controller.ts` (import paths)
- `backend/prisma/competition.prisma`
- `backend/prisma/migrations/20261204100000_leaderboard_score_index/migration.sql`
- `backend/test/leaderboards.test.cjs`
- `backend/test/competition.e2e.cjs`

### Godot

- `ui/competition/competition_hub_screen.gd`
- `ui/competition/leaderboard_screen.gd`
- `scenes/competition.tscn`
- `scenes/competition_leaderboards.tscn`
- `services/scene_router.gd`
- `ui/components/arcade_bottom_navigation.gd`
- `ui/safe_screen.gd`
- `ui/menu_screen.gd`
- `ui/online/online_screen.gd`
- `i18n/en.po`, `i18n/tr.po`
- `tests/os19_competition.gd`, `tests/run.sh`, `tests/ui_redesign.gd`

## API endpoints

| Method | Path | Notes |
|--------|------|-------|
| GET | `/api/v1/leaderboards` | Paginated board (`scope`, `period`, mode/duration/rules, `cursor`) |
| GET | `/api/v1/leaderboards/me` | Current player rank row |
| GET | `/api/v1/leaderboards/near-me` | ±5 positions around self |
| GET | `/api/v1/config` | Feature availability (unchanged) |
| PATCH | `/api/v1/players/me` | Profile country ISO-2 (unchanged) |
| POST | `/api/v1/competitive-runs/*` | Ticket/evidence/submit (unchanged; invalidates LB cache on accept) |

### Entry shape (public)

`public_code`, `display_name`, `avatar_id`, `country`, `level`, `score`, `rank`, `position` — no Firebase UID / email.

## Database changes

Additive migration only:

```sql
CREATE INDEX IF NOT EXISTS "CompetitiveScore_partition_score_idx"
ON "CompetitiveScore"("partition", "score");
```

Existing `partition + acceptedAt` and `playerId + partition` indexes retained. No historical migration edits.

## UI screens

| Screen | Path | Role |
|--------|------|------|
| Competition Hub | `res://scenes/competition.tscn` | Module launcher + season/ranked CTAs |
| Leaderboards | `res://scenes/competition_leaderboards.tscn` | Full online boards |
| Online account/social | `res://scenes/online.tscn` | Auth, friends, duels, bridge to boards |
| Local progression | `res://scenes/progression.tscn` | Challenges/missions (still reachable) |

## Feature flags

Client respects backend `/config` features. **Do not flip production flags automatically.**

Required for leaderboards:

- `FEATURE_ONLINE_AUTH=true`
- `FEATURE_GLOBAL_LEADERBOARDS=true`
- `FEATURE_COUNTRY_LEADERBOARDS=true` (optional; enables Country filter)

Leave off until OS-20+ unless intentionally shipping:

- `FEATURE_RANKED_PLAY`
- `FEATURE_FRIENDS`
- `FEATURE_DUELS`
- `FEATURE_ONLINE_DAILY_CHALLENGES`
- `FEATURE_SEASONS`

## Test results

| Suite | Result |
|-------|--------|
| `backend` `npm test` | Pass (incl. `levelFor` + cache invalidation) |
| `backend` `competition.e2e.cjs` | Requires `OS10_TEST_DATABASE_URL` (updated fixtures; not run here without DB) |
| `tests/os19_competition.gd` | Pass (20 checks: scenes, nav, EN/TR) |

No intentional regressions to wallet, shop, or entitlement flows.

## Production deployment commands

Do **not** auto-deploy. Suggested VPS sequence after review:

```bash
cd /opt/onesecond-api   # adjust to deploy path
git pull
cd backend
npm ci
npx prisma migrate deploy --schema prisma
npm run build
# enable only after migrate + health check, via env/systemd:
# FEATURE_ONLINE_AUTH=true
# FEATURE_GLOBAL_LEADERBOARDS=true
# FEATURE_COUNTRY_LEADERBOARDS=true
sudo systemctl restart reflexrush-api   # service name may differ
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/config | jq .features
```

Redis must remain reachable (`REDIS_URL`). Cache keys: `os:lb:ver:<partition>` + `os:lb:<version>:…` (TTL 20s).

## Known gaps

- Pull-to-refresh is button/refresh based (no native overscroll gesture).
- Podium/self card empty until verified competitive scores exist and Ranked is enabled.
- Season card is placeholder until `FEATURE_SEASONS` + live season data.
- Friends-scope boards remain behind `FEATURE_FRIENDS` (not forced on).
- Monthly/seasonal filters exist on API; hub leaderboard UI surfaces All Time / Weekly / Daily per product focus.

## Next steps — OS-20 Ranked Play

1. Enable `FEATURE_RANKED_PLAY` in staging; wire hub “Play Ranked” to polished ticket UX.
2. Surface season RP / tier progression using `CompetitiveSeason` + weekly objectives.
3. Confirm client evidence streaming + submit path against production ticket signing key.
4. Populate leaderboards only via accepted receipts (already enforced); add staging soak for cache invalidation under load.
5. Keep Remove Ads / Supporter Pack entitlements unchanged relative to competition ads placement.

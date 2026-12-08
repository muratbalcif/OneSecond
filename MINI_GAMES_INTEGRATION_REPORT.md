# Mini Games Integration: Backend, Godot Client and MZG Studio Admin

Date: 2026-12-08. Nothing was deployed, and no production data was changed. The only production access was a read-only `GET https://reflexrush-api.mzgstudio.com/api/v1/config`.

## What was already there

I checked the source before writing anything, so nothing below duplicates existing work.

| Requirement | State before this change |
| --- | --- |
| Godot fetching remote config, validation, cache, offline fallback | **Done in OS-43D.** `services/online/live_ops_config.gd` validates every field and the casual catalog floor, rejects stale versions, and caches per origin. `tests/os43d_liveops.gd` covers it (40+ checks). |
| Config applied between runs only | **Done.** `gameplay_screen.gd` takes `live_games_snapshot()` when a run begins, and `GameController` keeps it for the whole run and on resume. |
| Deterministic competitive rules | **Done.** `CasualLiveOps.for_run` returns `{}` for daily challenges and any mode outside `classic`, `survival`, `zen` and `marathon`. Ranked and duels use the signed `RANKED_CATALOG`. |
| Casual telemetry: play count, success, response time, abandonment, tutorial and hint usage | **Collected since OS-43G.** The events are `minigame_selected`, `minigame_outcome` and `minigame_help`. `/admin/analytics/minigames` aggregates them. |
| Client version reporting | **Missing.** The client never said which config version it had applied. |
| Full catalog with names, defaults and merged overrides | **Missing.** The backend sent ids and categories only. |
| Studio compatibility and sync | **Hardcoded and wrong.** It said "The Godot client does not yet consume remote mini-game configuration". |

## Root causes

1. **Empty Game Catalog.** The old Studio catalog read games only from the published payload's `games` map. Production has never published a mini-game override: the live `/config` shows `minigames.version: 0` with payload `{games:{}}`. So the list was empty even though 42 games are registered. The earlier `catalog` field (commit `29f1c68`) fixes this, but only once the backend is deployed.
2. **Compatibility warnings.** These were static text written before OS-43D. The client has consumed `live.minigames` since OS-43D, and the warning text was never revisited.
3. **The `NOT_FOUND` and `CONFIG_DOMAIN_NOT_FOUND` errors from the previous report: correction.**
   - The public API on `reflexrush-api.mzgstudio.com` already serves `live.ai` and `live.bots`. Those were added in the same commit (`7bafcbd`) as the `ai` domain and the managed-challenge routes.
   - So the Studio gateway is not reaching that process. It is reaching an **older backend instance**: a different `REFLEX_RUSH_ADMIN_ORIGIN` host, a tunnel to another machine, a stale replica or process manager worker, or a local backend.
   - The error bodies carry the backend's own `requestId`. The Studio gateway never emits these codes.
   - Confirming which instance it is needs the Worker secret, which I cannot read. Check `REFLEX_RUSH_ADMIN_ORIGIN` against the host that serves the public API.

## Changes

### Backend (OneSecond `backend/`)

- **`src/admin/live-config.ts`**
  - `MINIGAME_CATALOG` gives, for every registered game, its category and minimum difficulty from `data/game_rules.tres`, plus English and Turkish display names. The Godot client has no display names, only per-round prompts, so these names are new product copy and need review.
  - `effectiveCatalog(payload)` merges registry defaults with the published overrides the way the client applies them. An override can narrow the registry minimum difficulty but never widen it.
  - Each game reports: id, localized name, category, enabled, weight, modes, min and max difficulty, round durations, `min_client_version`, and whether it is overridden.
- **`src/admin/live-config.service.ts`**
  - `GET /admin/config/minigames` returns `catalog` (merged) and `client_sync`.
  - `client_sync` is measured from the last 7 days of consented `game_start` events. It contains the applied versions (players, runs, last seen), the last successful sync, and the app versions by platform with how many players report a version.
  - Players being deleted are excluded. Bots are never in `AnalyticsEvent`.
- **`src/analytics/event-schema.ts`**: `game_start` may now carry `config_version` (0 to 2^31−1). Every other event still rejects it.
- **`src/analytics/analytics.service.ts`**: the mini-game report adds casual-only counts:
  - `casual_plays`, `casual_success_rate`, `casual_abandonment_rate`, `casual_p50` and `practice_plays`, over the offline modes
  - `competitive_plays`, so casual and competitive numbers are never summed together
- **Migration `20261212120000_os43_minigame_config_sync`**: `ALTER TABLE "AnalyticsEvent" ADD COLUMN "configVersion" INTEGER;`. It is additive and nullable; older clients leave it empty.
- **Tests**
  - `os43-admin.test.cjs`: categories and minimum difficulties are checked against the `.tres` registry, and names in both languages are required. A new test covers the merge rules.
  - `analytics.test.cjs`: checks that `config_version` is accepted only on `game_start`.
  - `migration-order.test.cjs`: includes the new migration.
  - `os43-admin.e2e.cjs` has a new Admin → public config → client sync test. It can write the public `/config` document for Godot.

### Godot client

- `online_service.gd`: new `live_games_version()`.
- `gameplay_screen.gd`: reads the version at the same moment as the snapshot. Casual `game_start` reports it as `config_version`; daily challenges and ranked runs do not.
- `analytics_queue.gd`: validates `config_version` (only on `game_start`, only as an integer).
- `tests/os43g_analytics.gd`: covers the new field.
- `tests/os43_minigame_sync.gd` (new): ingests the backend-written document and checks validation, the run-start snapshot, how the next casual run applies it, the cache, and offline reuse. It skips when no fixture is given. Registered in `tests/run.sh`.
- `tests/minigames-flow.sh` (new): runs the whole Admin → Backend → Godot flow on throwaway PostgreSQL and Redis.

### MZG Studio (`os43b-reflex-rush-admin`)

- **`minigames.tsx`**
  - **Catalog:** localized backend names, weight column, merged status, difficulty, and a details drawer with modes, round durations and the source (published override or default). Older backends still work through the previous merge path, with a notice.
  - **Sync banner** (replaces the hardcoded warnings), all measured:
    - published version
    - players on that version out of those reporting
    - last successful sync
    - status: In sync, Partially applied or No data
  - **Compatibility banner:** `min_client_version` against the app versions players report, flagging outdated clients. If the backend does not report sync, it says so instead of guessing.
  - **Performance:** "Casual play (client telemetry)" and "Server-verified competitive" are separate sections, with tutorial and practice usage shown as measured.
- **`labels.ts`**: English and Turkish for all new text. The outdated `gamesWarning` and `notSupported` were removed.
- **Tests:** a new Playwright test for merged rules, sync and the casual/competitive split. `reflex-rush.spec.ts` now asserts that the outdated warning does not come back.

The draft, preview, publish and rollback flow, role checks, HMAC gateway, idempotency and audit logging are unchanged. The allowlist stays at 95 operations, because the new data rides on existing routes.

## Tests

| Suite | Result |
| --- | --- |
| Backend unit (`npm test`) | 104 passed |
| Backend isolated e2e (`test/run-isolated.sh`, PostgreSQL 18 and Redis) | 51 passed, 1 skipped, including the new mini-game flow |
| Migration fresh, populated upgrade, drift and backup/restore (`test/migration-fresh.sh`) | No difference detected |
| Godot `tests/os43_minigame_sync.gd` against the backend-written `/config` | 9/9 passed: Studio publish v1 validated and applied, disabled game excluded and weight 60 used in the next classic run, cached, reused offline |
| Godot full suite (`./tests/run.sh`) | See the note in the session summary. An earlier run today failed only `os36` "countdown measures the real time to the weekly reset", which is time-dependent and does not touch mini-games. |
| Studio lint, typecheck, API tests | passed; API 28 passed and 1 skipped |
| Studio Playwright, desktop and mobile | 42 passed |

## Remaining blockers and limits

1. **Gateway target.** Find out why Studio reaches a backend without the OS-43F.1 routes (see root cause 3). Until that is fixed, Studio cannot show this work in production.
2. **Deployment.** Release the backend with this change and its migration. Release a client build that sends `config_version`. Until clients update, sync shows "No data" or partial coverage, which is correct.
3. **Measurement scope.**
   - Sync covers players who allowed analytics and started a casual run in the last 7 days.
   - Players who disabled analytics are never counted, and a run with no network reports later, when the queue uploads.
   - Per-game abandonment in casual play counts only explicitly abandoned rounds.
4. **Display names.** The 42 English and Turkish names in `MINIGAME_CATALOG` are new copy and should be reviewed. They are not shown in the client.
5. **Modes without live config.** `focus` and `practice` accept live config in validation, but `CasualLiveOps.SUPPORTED` applies it only to `classic`, `survival`, `zen` and `marathon`. Studio shows the published modes as is; a note in the configuration form would help.

## Deployment steps (manual, not run)

1. Back up the OneSecond database.
2. Release the backend from `main`. Run `npm run migrate:deploy`, then restart every API process or replica.
3. Confirm the public config still answers:

```bash
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/config
```

4. Point the Studio API Worker's `REFLEX_RUSH_ADMIN_ORIGIN` at that same backend (it is a secret: `wrangler secret put`), or fix the stale instance it reaches.
5. Merge `os43b-reflex-rush-admin` into Studio `main`, then build and deploy the admin. See `OS43H_ADMIN_DEPLOYMENT.md`.
6. Open Mini Games, read-only. Expect:
   - 42 games with names
   - the sync banner shows `v0` and "No data" until an updated client reports
7. Ship a Godot build with this change. Confirm `game_start` events carry `config_version` and the sync banner fills in.

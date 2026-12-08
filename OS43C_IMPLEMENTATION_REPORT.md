# OS-43C Implementation Report — Production Player & Season Management

OS-43C extends the OS-43B Reflex Rush workspace in **muratbalcif/mzgstudio** (branch `os43b-reflex-rush-admin`) and the OS-43A admin API in **muratbalcif/OneSecond**. It reuses the OS-43B gateway (RRADMIN1 signing, endpoint allowlist, RBAC, idempotency passthrough), the generated API contract, the shared operation forms and the Studio design system. Nothing was deployed and no production data was read or changed.

## Audit of OS-43A and OS-43B before changes

| Requirement | Already present | OS-43C change |
| --- | --- | --- |
| Search by username, player ID, friend code | Backend `q` matches UUID, `OS-XXXXXX` code, username prefix or display name | None |
| Filter by active / suspended | Backend `status` filter (also `deleting`) | None |
| Filter real players vs guests | Missing | Backend `account=registered\|guest` filter |
| Filter bots | Bots are synthetic `BotPlayer` rows, not players | Read-only **Bots** directory in Players, with an explanation |
| Server-side pagination | Cursor pagination, `limit` ≤ 100 | None |
| Server-side sorting | Fixed newest-first | Backend `sort=created_desc\|created_asc` |
| Registration, last activity, level, XP, SC, RP, league, status | Registration, activity, RP, league and status only | Backend list adds `level`, `total_xp`, `sc_balance`; Studio shows all columns |
| Detail tabs | 11 backend sections, labelled generically | Tabs renamed and split: Overview, Progression, Wallet, Inventory, Purchases, Games, Ranked, Seasons, Friends, Duels, Devices, Notifications, Moderation, Operations |
| SC grant/correction, cosmetics, suspend/unsuspend, revoke sessions, support messages, notes | All present in OS-43A and OS-43B | None |
| Confirmation, permission checks, audit reasons, idempotency | Two-step confirm dialog, per-actor grants plus backend RBAC, DTO reason fields, idempotency key reused on retry | None |
| Refresh after success | Query cache invalidated after every mutation | None |
| No passwords, tokens or credentials | Backend rejects `/players/{id}/passwords`; devices omit push tokens; e-mail masked without `players.pii` | None |
| Load seasons including `season_01` | Read from the backend, never seeded by Studio | None |
| Active season, countdown, participants, distribution, leaderboard | Active season row and leaderboard panel only | Countdown, participants and league distribution (reward preview) on the season list and detail |
| Draft create, edit, duplicate | Single long form | Three-step wizard (identity and names → schedule → rules and rewards). Duplicate defaults its start to the source season's end |
| Localized names, dates, minimum matches, RP carryover, SC and cosmetic rewards | Present | Dates use Europe/Istanbul controls |
| Reward eligibility and estimated distribution | `reward-preview` panel | Also shown inline for the active season |
| Schedule, start, cancel, finalize, archive, retries | Present with exact-code confirmation for start and early finalize | None |
| Prevent overlap and duplicate rewards | Backend `SEASON_OVERLAP`, unique reward rows, `SEASON_NOT_FINALIZING` guards | None |
| Lock active season rules | Backend `SEASON_FROZEN`; Studio hides edit for started seasons | "Rules locked" notice on started seasons |
| Finalization progress and failed grants | Raw detail and `reward-failures` panel | Finalization job and reward status counts shown at the top of details |
| Schedule next season during active one | Backend allows a non-overlapping `SCHEDULED` season | Next scheduled season and its countdown shown under the active season |
| Never auto-create or activate | Opening the workspace issues only GET requests | Covered by a test |

## Changes

**OneSecond backend** (`backend/src/admin/`)
- `admin.dto.ts`: `PlayerSearchQuery` accepts `account` (`registered`, `guest`) and `sort` (`created_desc`, `created_asc`). Other values return 400.
- `admin-players.service.ts`: applies both, and each list row now carries `level` (the same `levelFor` the leaderboards use), `total_xp` (progression snapshot) and `sc_balance` (currency wallet, 0 when absent). Reads only; no schema or migration change.
- `OS43_ADMIN_OPENAPI.json`: documents the two new query parameters.
- `test/os43-admin.e2e.cjs`: asserts the new fields, both filters, ascending order and rejection of unsupported values.

**MZG Studio** (`apps/admin/src/reflex-rush/`, `packages/shared`)
- `packages/shared/src/reflex-rush-contract.ts` regenerated from the updated OpenAPI file.
- `players.tsx`: new list columns, Bots directory, tab renaming, social section split into Friends and Duels.
- `seasons.tsx`: draft wizard, active-season countdown, participants and league distribution, next scheduled season, finalization progress, rules-lock notice, duplicate start default.
- `operation.tsx`: every `*_at` field is now a Europe/Istanbul `datetime-local` control converted to a UTC ISO instant before sending; ISO instants in tables and details display in Istanbul time with the UTC value as a tooltip. The Istanbul helpers moved here from `managed-challenges.tsx`, which now imports them, so there is a single implementation.
- `labels.ts`: English and Turkish strings for every new label.
- `workspace.css`: wizard step styles; the submit button stays hidden until the last wizard step.
- `tests/os43c-management.spec.ts`: two new Playwright scenarios, run on desktop and mobile.

## API coverage

All 29 player and season operations in the contract are reachable from the workspace, subject to the actor's grants:

| Operation | Permission | Studio |
| --- | --- | --- |
| `GET /players` (q, status, account, sort, league, platform, date ranges, cursor) | players.read | Directory and filters |
| `GET /players/deletion-requests` | players.deletion.review | Directory tab |
| `GET /players/{id}`, `GET /players/{id}/{section}` | players.read (+ purchases.read / moderation.read for those sections) | Detail tabs |
| `POST /players/{id}/suspend`, `/unsuspend` | players.suspend (permanent needs players.suspend.permanent) | Operations |
| `POST /players/{id}/revoke-sessions` | players.sessions.revoke | Operations |
| `POST /players/{id}/wallet-adjustments` | economy.grant (negative corrections need economy.correct) | Operations |
| `POST /players/{id}/cosmetics/grant`, `/revoke` | cosmetics.grant | Operations |
| `POST /players/{id}/messages` | notifications.send | Operations (support message) |
| `POST /players/{id}/notes` | players.notes | Operations |
| `POST /players/{id}/rp-corrections` | ranked.correct | Operations |
| `POST /players/{id}/deletion-review` | players.deletion.review | Operations, only while deleting |
| `GET /seasons`, `GET /seasons/{id}` | seasons.read | List, active summary, details |
| `POST /seasons`, `PATCH /seasons/{id}` | seasons.write | Wizard (PATCH only before start) |
| `GET /seasons/{id}/reward-preview`, `/reward-failures` | seasons.read | Panels and active distribution |
| `GET /seasons/{id}/leaderboard` | ranked.read | Panel |
| `POST /seasons/{id}/duplicate`, `/schedule`, `/start`, `/cancel`, `/finalize`, `/retry-rewards`, `/retry-finalization`, `/archive` | seasons.write (+ seasons.exceptional for early start or finalize) | Operations, shown only in valid states |

## Test results

All runs were local and isolated. Studio tests mock the admin API at the browser; backend e2e runs against a throwaway PostgreSQL and Redis created in a temp directory by `backend/test/run-isolated.sh`.

| Suite | Command | Result |
| --- | --- | --- |
| Backend build and unit tests (includes RRADMIN1 signature, replay window, RBAC matrix) | `cd backend && npm test` | 99 passed, 0 failed |
| Backend admin e2e (players, wallet ledger, suspensions, sessions, season lifecycle, no duplicate rewards, idempotency replay, audit rows, concurrency) | `cd backend && LC_ALL=en_US.UTF-8 sh test/run-isolated.sh` | 47 passed, 1 skipped (opt-in push load test) |
| Studio API gateway (HMAC compatibility, replay, RBAC, idempotency, upstream errors, secret redaction) | `pnpm --filter @mzg/api test` | 28 passed, 1 skipped (pre-existing skip) |
| Studio admin Playwright (OS-43B, OS-43E/F/G and new OS-43C specs, desktop and mobile) | `cd apps/admin && npx playwright test` | 34 passed |
| Studio type-check | `pnpm --filter @mzg/admin typecheck`, `pnpm --filter @mzg/shared typecheck` | Pass |
| Godot LiveOps (OS-43D) regression | `godot --headless --path . -s res://tests/os43d_liveops.gd` | Pass |

The new Playwright scenarios check that filters and sort reach the server as query parameters, that new columns and tabs render, that Bots stay read-only, that `season_01` loads with countdown, participants and distribution while issuing no writes, and that the wizard sends Istanbul 03:00 as `00:00:00.000Z` UTC exactly once.

Existing balances and season history: the only backend change is to a read path, so it cannot change balances or season rows. The e2e suite also re-checks wallet ledger totals and season reward uniqueness.

## Deployment requirements

1. **OneSecond backend:** deploy the updated `backend/` build. No migration and no new environment variables are needed. Existing OS-43A variables (`FEATURE_ADMIN_API`, `ADMIN_API_KEYS`) are unchanged.
2. **MZG Studio:** deploy the admin SPA and API Worker from `os43b-reflex-rush-admin`. Worker secrets are unchanged from OS-43B (`REFLEX_RUSH_ADMIN_ORIGIN`, `REFLEX_RUSH_ADMIN_KEY_ID`, `REFLEX_RUSH_ADMIN_SECRET`, `REFLEX_RUSH_ADMIN_ROLE_BINDINGS`); see `OS43B_GATEWAY_SETUP.md`.
3. Deploy the backend first. An older backend rejects the new `account` and `sort` parameters with 400, which Studio shows as a request error; leaving the filters empty still works.

## Remaining blockers and limits

- Sorting is by registration date only. Sorting by last activity, RP or SC would need cursor pagination over nullable related columns and was left out.
- `level` and `total_xp` come from the cloud progression snapshot, so players who never synced show 0. The list reads the whole snapshot JSON for at most 100 rows; move `total_xp` to a column if the list becomes slow.
- Europe/Istanbul is treated as fixed UTC+3 (true since 2016). If Turkey restores daylight saving, switch the helpers in `operation.tsx` to a time-zone library.
- The season code pattern in the contract is uppercase (`^[A-Z0-9_-]{2,32}$`).
- Concurrent mutations were tested by the backend e2e suite and by the idempotent-retry Playwright test, not against a staging deployment.
- The OS-43B blockers still apply: provision Worker secrets and per-actor grants, verify Cloudflare Access on staging, and run Android and iOS device checks.
- Nothing is pushed. The OneSecond changes and the OS-43B docs are uncommitted.

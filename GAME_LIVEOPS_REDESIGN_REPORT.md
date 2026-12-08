# Game LiveOps Redesign: Mini Games, AI & Matchmaking, Challenges, Bots

Date: 2026-12-08. Nothing was deployed, and no production data or configuration was changed.

## Resolved API errors

> **Correction (2026-12-08, see MINI_GAMES_INTEGRATION_REPORT.md):** the public API on `reflexrush-api.mzgstudio.com` already serves `live.ai` and `live.bots`, which shipped in `7bafcbd`. The gateway therefore reaches an older backend instance, not that process. Check `REFLEX_RUSH_ADMIN_ORIGIN`.

| Error | Page | Cause | Fix |
| --- | --- | --- | --- |
| `CONFIG_DOMAIN_NOT_FOUND` on `GET /config/ai` | AI & Matchmaking | The running backend predates OS-43F.1 (`7bafcbd`), which added the `ai` and `bots` domains to `LIVE_DOMAINS`. `live-config.service.ts` throws this code for any domain it does not know. | No code change needed: the current `main` has both domains. **Deploy the backend.** |
| `NOT_FOUND` on `GET /challenges/managed` and `/challenges/templates` | Challenges | The same commit added `AdminLiveOpsController`. Without it, Nest has no route, so the request reaches the generic `NOT_FOUND`. | Same: **deploy the backend.** |

How this was established:

- The Studio allowlist and the frontend call exactly the paths and methods defined in `admin-liveops.controller.ts` and `admin.controller.ts`, so the contract matches.
- `reflexrush-api.mzgstudio.com` answers `401` on `/api/v1/admin/*` without a signature, so it is reachable.
- I could not read the deployed version without production credentials. The cause is inferred from the two error codes, which only an older build can return.

## Backend change (OneSecond)

`GET /admin/config/minigames` now also returns `catalog: [{id, category}]` for all 42 registered games. Before this, Studio could only list games that had a published override.

- `MINIGAME_CATEGORY` was added to `live-config.ts`.
- `tests/os43-admin.test.cjs` now checks both the ids and the categories against `data/game_rules.tres`.
- The change is additive. There is no new route, no migration, and the allowlist count stays at 95.

## Changed files

**OneSecond**

- `backend/src/admin/live-config.ts`
- `backend/src/admin/live-config.service.ts`
- `backend/test/os43-admin.test.cjs`
- this report

**mzgstudio** (`os43b-reflex-rush-admin`)

- `apps/admin/src/reflex-rush/kit.tsx` (new). Shared components:
  - KPI card that tells unavailable data apart from a measured zero
  - icon tabs
  - error panel showing the code, request id and a Retry button
  - skeleton loader
  - drawer
  - status badge
  - footer pager
- `apps/admin/src/reflex-rush/management.tsx`. `QueryState` now uses the skeleton and the error panel on every page.
- `apps/admin/src/reflex-rush/minigames.tsx`:
  - Catalog: the real games, with category, difficulty range, status and last update, plus a details drawer.
  - Performance tab.
  - Configuration tab: the existing draft, preview, publish and rollback flow.
  - Version history tab.
  - A compatibility banner and a "Not supported" sync badge. Both are accurate: the Godot client does not read remote mini-game config.
- `apps/admin/src/reflex-rush/competition-ops.tsx`:
  - Bots: KPI cards, a synthetic badge, a searchable table with page size and paging in the footer, a details drawer with a technical section, and the current population settings next to the policy editor.
  - AI & Matchmaking: KPI cards, a runtime policy list, and the AI-ranked RP lock banner.
- `apps/admin/src/reflex-rush/managed-challenges.tsx`:
  - icon tabs for Daily, Weekly, Special Events, Season Missions and Templates
  - KPI cards
  - list and calendar views
  - creation and details in drawers
  - built-in daily history kept
- `apps/admin/src/reflex-rush/labels.ts`: English and Turkish labels for all new text.
- `apps/admin/src/reflex-rush/workspace.css`: styles for the new components.
- `apps/admin/tests/liveops-redesign.spec.ts` (new).
- `apps/admin/tests/os43f-management.spec.ts`: the create-challenge button name changed.

## Rules kept

- **No invented data.** The catalog shows real game ids only. The ids in the reference design (`reflex_tap`, `sequence_memory`, and so on) do not exist. The client has no display names for games, so names are title-cased from the id.
- **Unavailable is not zero.** A KPI with no data shows "Unavailable" with "Not measured"; a measured zero shows `0`. The tests check both.
- **AI-ranked RP stays off.** It is shown as locked, and no control exists for it.
- **Bots are kept separate.** They are labelled synthetic, and the details drawer states that they are excluded from verified rankings, competitive rewards and human-player analytics. The backend already enforces this.
- **Challenges are gated by client version.** Old mobile clients are already blocked in the backend: `managed.service.ts` compares the client version with `min_client_version`, which the form requires.
- **Request handling is unchanged.** The RBAC (`allowed(operation)`), HMAC gateway, idempotency and audit paths are the same; every write still goes through the existing `MutationForm`.

## Test results

| Suite | Result |
| --- | --- |
| Backend unit (`npm test`) | 102 passed |
| Godot (`./tests/run.sh`) | passed |
| Studio `pnpm lint`, `pnpm typecheck` | passed |
| Studio API (`pnpm test`) | 28 passed, 1 skipped (the cross-repo e2e, which needs a database) |
| Admin Playwright, desktop and mobile | 40 passed, including 6 new |

## Remaining blockers and limits

1. **Backend deployment.** The production backend must run the current `main`, which includes OS-43F.1 and this catalog change. Until then the pages show the API code and request id with Retry. Mini Games shows a note that the backend does not report the full catalog.
2. **No match-history endpoint.** The Match History tab shows matchmaking ticket states and points to the AI policy's publishing history. A per-match list would need a new backend route and a review of the allowlist count.
3. **Unmeasured challenge metrics.** Participation and completion rates exist only per challenge, in the details drawer, not as page-wide KPIs.
4. **Visual check.** The pages were checked through Playwright only. The layout has not been reviewed against the screenshots in a real browser.
5. **Earlier blockers still open.** The items in `OS43H_INTEGRATION_CHECKLIST.md` still apply: the network path, secrets, Access and role bindings.

## Deployment steps (manual, not run)

1. Back up the OneSecond database, then release the backend from `main`. No new migration is needed for this change. Restart the API and confirm `GET /api/v1/admin/config/ai` returns 200 through the gateway.
2. Merge `os43b-reflex-rush-admin` into `main` in mzgstudio, then run `pnpm --filter @mzg/admin build && pnpm deploy:admin`. See `OS43H_ADMIN_DEPLOYMENT.md`.
3. Open Mini Games, AI & Matchmaking, Challenges and Bots. Confirm the following, read-only:
   - no `NOT_FOUND` or `CONFIG_DOMAIN_NOT_FOUND`
   - 42 games in the catalog
   - the bots table paginates

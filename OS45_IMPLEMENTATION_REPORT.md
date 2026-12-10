# OS45 — Support Center: Implementation Report

Scope: Reflex Rush app (Godot), NestJS backend (`backend/`), MZG Studio Admin + gateway (`~/Projects/Extra/mzgstudio`).
Nothing was deployed and nothing was committed.

## 1. What was built

### Mobile (Godot) — inside the existing Settings screen and neon design system
| Area | Where | Notes |
|---|---|---|
| Help & FAQ | `ui/settings/support_pages.gd` (`help`), `services/support/support_faq.gd` | 7 categories × 3 Q/A (Getting Started, Game Modes, Competition, Account, Purchases, Rewards, Troubleshooting). Text lives in `i18n/en.po` / `i18n/tr.po` → bundled, offline, follows the app language. Live search over translated question, answer and category; empty-search state. "Still need help?" links to Contact Us, My Requests, Replay Tutorial. |
| Contact Us | `support_pages.gd` (`contact`) | Open to everyone: players without an account automatically get the existing guest session (requests are tied to that device's guest account; a note says so). Category picker (Technical, Purchase, Account, Player report, Suggestion/feedback, Other), subject, description, optional screenshot (native file picker; re-encoded to JPEG ≤ 600 KB, which also strips EXIF/location), diagnostics toggle **off by default**, "never share passwords/recovery codes/card details" warning. Draft survives failed sends. Validation before any network call. |
| My Requests / Request detail | `support_pages.gd` (`tickets`, `ticket`) | Status pills (Open, In progress, Waiting for you, Resolved, Closed), "New reply" marker, conversation bubbles (player vs support team — staff ids are never shown), screenshot marker, status history, reply box, close request (confirm dialog), closed-state hint. Loading / empty / offline / error + retry states. |
| Privacy & Terms | `settings_screen.gd` (`_privacy`) | Privacy Policy (real URL, localized), Data We Collect (in-app page, `data_collection`), in-app account deletion entry; Terms, Community Guidelines and web Account & Data Deletion appear only once a real URL is configured (see §5). |
| Privacy Choices | `settings_screen.gd` | Google UMP privacy options row (re-editable via `MonetizationService.show_privacy_options`, unchanged), iOS-only ATT state row (from `ConsentService.att_authorization`), analytics consent toggle. |
| About | `settings_screen.gd` (`_about`), `support_pages.gd` | Logo, version + build number, MZG Studio, website, rate app (store page), share app (native share), open-source licenses page (bundled fonts + Godot license text). |
| Push deep link | `services/notifications/deep_link_router.gd` | New destination `SUPPORT_TICKET` → opens the ticket (`SettingsScreen.pending_ticket_id`). |
| Client | `services/support/support_client.gd` | Typed wrappers over `OnlineService.call_api`, payload builder (only form fields; diagnostics only with consent), error-code → localized key mapping. |

The hub's "Contact Us" row now opens the in-app form (it previously opened an unconfigured `support_url`, which is no longer read). A "My Requests" row was added to the hub's Support section.

### Backend (NestJS)
- `prisma/support.prisma` + migration `20261215120000_os45_support_center` (additive: 4 new tables, FK to `Player` with `ON DELETE CASCADE`, so account deletion removes tickets).
- `src/support/support.rules.ts` — statuses, transitions, secret scrubbing, attachment validation, diagnostics allow-list.
- `src/support/support.service.ts`, `src/support/support.module.ts` — player API.
- `src/admin/admin-support.controller.ts` — admin API behind the existing HMAC `AdminGuard` + RBAC + idempotency interceptor.
- Reused: `AuthGuard`/`CurrentPlayer`, `RedisService.rate`, `AdminAuditService` (written inside each mutation's transaction), `raiseNotification` (inbox + push outbox), player `AuditLog`.
- No feature flag: support is always on for signed-in players (requires `FEATURE_ONLINE_AUTH`). New permissions `support.read` / `support.reply` / `support.manage`, new notification types `SUPPORT_TICKET_REPLY` / `SUPPORT_TICKET_RESOLVED` with destination `SUPPORT_TICKET`.

### MZG Studio Admin
- `apps/admin/src/reflex-rush/support.tsx` — **Support Tickets** section (Operations group): status KPI dashboard, compact searchable table with pagination, collapsible filters (category, priority, unassigned), drawer with conversation (player / support / internal-note styling), on-demand screenshot viewing, reply (with resulting status), internal note, assign / clear assignment, priority, resolve / close / reopen / in-progress / waiting transitions, player profile (ticket summary + existing `/players/{id}` detail), shared diagnostics, purchase reconciliation (read-only list of the player's store purchases, opens the existing `/purchases/{id}` detail — never grants), status history and audit history.
- `packages/shared/src/reflex-rush-contract.ts` — 9 support operations + 4 body schemas added to the gateway allow-list (95 → 104; generator guard and gateway test updated to match).
- Labels EN/TR in `labels.ts`, styles in `workspace.css`.

## 2. Security & privacy properties
- **Ownership:** every player route filters by `playerId`; other players' tickets/attachments return 404 (indistinguishable from missing).
- **RBAC:** read = SUPER_ADMIN, GAME_ADMIN, PLAYER_SUPPORT, MODERATOR; reply/status/notes = SUPER_ADMIN, PLAYER_SUPPORT, MODERATOR; assign/priority = SUPER_ADMIN, PLAYER_SUPPORT. Enforced by the backend guard and by the gateway allow-list.
- **Rate limits:** ticket creation 3/min, replies 10/min per player (Redis), max 5 unresolved tickets per player; admin calls use the existing admin rate limit.
- **Attachments:** PNG/JPEG only, validated by magic bytes (client-declared type is ignored), ≤ 600 KB; stored as `bytea` in PostgreSQL (private: no public URL, served only to the owner or an authorised admin through the signed gateway; each admin view is audited). Support routes get a 900 KB JSON body limit; all other routes keep `BODY_LIMIT_BYTES`.
- **No secrets collected:** the form has no password/token fields; server-side `scrubSecrets` redacts JWTs, `Bearer …`, long opaque tokens (≥ 80 chars, e.g. store purchase tokens) and `password:/şifre:/parola:` pairs before storage; diagnostics are an allow-list (`app_version, build, platform, os_version, device_model, locale`) and kept only when `share_diagnostics === true`; notification payloads go through the existing `sanitizePayload`.
- **Internal notes** (`author = INTERNAL`) and staff ids are never returned to players.
- **Purchases:** reconciliation shows references only (id, product, platform, status, environment, dates); grants still go through the existing verification flow.

## 3. API contracts

All player routes: `Authorization: Bearer <Firebase ID token>`, prefix `/api/v1`, always enabled (no feature flag). Errors use the standard `{ "error": { "code", "message", "requestId" } }` envelope.

| Method & path | Body | Response / errors |
|---|---|---|
| `GET /support/tickets?cursor=<uuid>` | — | `{ items: TicketSummary[], next_cursor }` (20 per page, newest activity first) |
| `POST /support/tickets` | `{ category, subject (3-120), description (10-4000), locale?: "en"\|"tr", screenshot?: base64, share_diagnostics?: boolean, diagnostics?: {…} }` | 201 `TicketDetail`; 400 `INVALID_REQUEST`, `ATTACHMENT_INVALID`; 409 `TOO_MANY_OPEN_TICKETS`; 429 `RATE_LIMITED` |
| `GET /support/tickets/:id` | — | `TicketDetail` (clears the unread flag); 404 `TICKET_NOT_FOUND` |
| `POST /support/tickets/:id/messages` | `{ body (1-4000), screenshot?: base64 }` | 201 `TicketDetail`; WAITING_FOR_USER/RESOLVED → OPEN; 409 `TICKET_CLOSED` |
| `POST /support/tickets/:id/close` | — | 200 `TicketDetail` |
| `GET /support/attachments/:id` | — | `{ id, mime, size, data_base64 }` (owner only) |

`TicketSummary = { id, category, subject, status, has_unread_reply, created_at, updated_at, resolved_at, closed_at }`
`TicketDetail = TicketSummary + { messages: [{ id, author: "player"|"support", body, created_at, attachments: [{ id, mime, size }] }], status_history: [{ status, at }] }`

Admin routes (`/api/v1/admin/support/*`, gateway-signed HMAC, `Idempotency-Key` on POST):

| Method & path | Permission | Body |
|---|---|---|
| `GET /summary` | support.read | → `{ by_status: {OPEN…CLOSED}, unassigned_open, urgent_open }` |
| `GET /tickets?status&category&priority&assignee(=id\|none)&q&player_id&cursor&limit` | support.read | `q` matches subject, player code, username or ticket/player id |
| `GET /tickets/:id` | support.read | → detail incl. internal notes, priority, assignee, diagnostics, player, status history, audit, purchases (PURCHASE tickets) |
| `POST /tickets/:id/reply` | support.reply | `{ body, status? }` (default → WAITING_FOR_USER; notifies the player) |
| `POST /tickets/:id/notes` | support.reply | `{ body }` (internal) |
| `POST /tickets/:id/status` | support.reply | `{ status, reason? }` — allowed: OPEN→IN_PROGRESS/WAITING/RESOLVED/CLOSED; IN_PROGRESS→OPEN/WAITING/RESOLVED/CLOSED; WAITING→IN_PROGRESS/RESOLVED/CLOSED; RESOLVED→OPEN/CLOSED; CLOSED→OPEN. RESOLVED notifies the player. 409 `INVALID_TRANSITION` |
| `POST /tickets/:id/assign` | support.manage | `{ assignee_id: string \| null }` |
| `POST /tickets/:id/priority` | support.manage | `{ priority: LOW\|NORMAL\|HIGH\|URGENT }` |
| `GET /attachments/:id` | support.read | → `{ id, mime, size, data_base64 }` (audited) |

Audit actions: `SUPPORT_TICKET_VIEWED, _REPLIED, _NOTE, _ASSIGNED, _PRIORITY, _STATUS, SUPPORT_ATTACHMENT_VIEWED` (target type `SUPPORT_TICKET`); player side writes `SUPPORT_TICKET_CREATED` to `AuditLog`.

## 4. Migration
`backend/prisma/migrations/20261215120000_os45_support_center/migration.sql` — creates `SupportTicket`, `SupportMessage`, `SupportAttachment`, `SupportStatusEvent` with indexes and FKs. No existing table or row is changed; safe to apply online. Rollback: drop the four tables (data loss limited to support data). `test/migration-order.test.cjs` now lists `20261214120000_bundle_discount` (it was missing from the list) and the new migration.

## 5. Configuration requirements
Backend: no flag to set (support needs only `FEATURE_ONLINE_AUTH`); existing `ADMIN_API_KEYS` need `PLAYER_SUPPORT` (and/or MODERATOR) roles for support staff. No new secrets.

Gateway (Worker): no new secrets; bind support staff in `REFLEX_RUSH_ADMIN_ROLE_BINDINGS` to `PLAYER_SUPPORT`/`MODERATOR`. Note the gateway caps request bodies at 256 KB (admin replies are text only, so this is fine).

App (`project.godot` → `[application]`), checked on 2026-12-10:

| Setting | Value | Status |
|---|---|---|
| `config/build` | `16` | Added; keep equal to Android `version/code` in `export_presets.cfg` on each release |
| `config/privacy_policy_url` | `https://mzgstudio.com/{lang}/legal/reflex-rush/privacy` | **Verified 200** (EN + TR, page title "Reflex Rush · Privacy policy") |
| `config/website_url` | `https://mzgstudio.com` | **Verified** (302 → `/en`, 200) |
| `config/android_store_url` | `https://play.google.com/store/apps/details?id=com.mzglabs.reflexrush` | **Verified 200** |
| `config/terms_url` | — | **Missing**: `https://mzgstudio.com/{en,tr}/legal/reflex-rush/terms` returns 404. Publish it in MZG Studio Legal, then set the setting. Row stays hidden until then. |
| `config/community_guidelines_url` | — | **Missing**: no such legal document kind exists in MZG Studio (`legalKinds` = privacy, terms, support, account-deletion, cookies, faq). Needs content + a page. |
| `config/account_deletion_url` | — | **Missing**: `/legal/reflex-rush/account-deletion` returns 404. Google Play requires a web deletion URL in the Data safety form. In-app deletion (Account & Security) works today. |
| `config/ios_store_url` | — | **Missing**: no App Store id known; Rate/Share show "Not configured" on iOS until set. |
| `/legal/reflex-rush/support`, `/faq` | — | 404; not needed by the app (support is in-app now). |

## 6. Tests and results (run 2026-12-10)
| Suite | Command | Result |
|---|---|---|
| Backend unit (incl. new `test/os45-support.test.cjs`: transitions, secret scrubbing, attachment magic bytes/size, diagnostics consent, RBAC, deep link) | `cd backend && npm test` | **120 / 120 pass** |
| Backend e2e (new `test/os45-support.e2e.cjs`, real PostgreSQL + Redis): create with screenshot, consent, scrubbing, ownership 404s, RBAC 403, admin list/search, notes hidden from player, assign/priority/reply audit, reply notification inbox row + deep link, full lifecycle incl. closed-reply refusal and reopen, open-ticket cap | `backend/test/run-isolated.sh` (ran with only os40/os43/os45 e2e files) | **OS-45 pass**, OS-40 pass. OS-43 admin has **1 pre-existing failure** unrelated to OS-45: "mini-games: admin publish reaches the public config…" expects 42 catalog games, the catalog now has 58. Note: on this Mac Postgres needs `LC_ALL=en_US.UTF-8` to start. |
| Gateway (vitest) | `cd apps/api && npx vitest run` | **32 pass, 1 skipped** (allow-list 104 operations, malformed support paths rejected) |
| Admin typecheck / lint | `cd apps/admin && npx tsc --noEmit && npx eslint src/reflex-rush/support.tsx` | clean |
| Admin e2e (new `tests/support-tickets.spec.ts`, desktop + mobile) | `cd apps/admin && npx playwright test tests/support-tickets.spec.ts` | **6 / 6 pass** |
| Godot OS-45 (new `tests/os45_support.gd`, suite `os45_support`): 134 keys translated EN+TR, FAQ categories/search EN+TR, validation, payload privacy, screenshot re-encoding, deep link, pages (FAQ, unavailable/sign-in/form states, privacy links, about) | `./tests/run.sh` | see §6.1 |
| Godot OS-31 settings regression (updated for in-app Contact Us) | `./tests/run.sh` | pass |

Device-specific behaviour still to verify on hardware (AGENTS.md): native file picker on Android (SAF `content://`) and iOS, UMP privacy options form, ATT state on iOS, share sheet, store links.

Manual captures: `godot --path . res://tests/os45_support_capture.tscn -- /abs/folder 390x844 tr`.

### 6.1 Full Godot suite
`./tests/run.sh`: 74 suites pass. Two failed in the first run:
- `os49` "13 allowlisted destinations" — caused by the new `SUPPORT_TICKET` destination; the test now expects 14 and passes when re-run on its own.
- `smoke` "unaffordable offers explain the SC shortfall and offer Get More SC" — **pre-existing**, unrelated to OS-45.

## 7. Deployment instructions (not executed)
1. Backend: deploy the build, run `npm run migrate:deploy` (additive migration). Support is live as soon as the build runs. Verify `GET /api/v1/support/tickets` returns 200 for a signed-in test account.
2. MZG Studio: deploy `@mzg/api` (gateway allow-list) **before** `@mzg/admin`, using the existing `pnpm deploy:api` / `pnpm deploy:admin` runbooks (dry-run first). Bind support staff roles.
3. App: publish Terms / Account deletion pages and set the missing URLs (§5), bump `config/build` together with `version/code`, then ship the app build. Older app versions are unaffected (new endpoints only).
4. Rollback: redeploy the previous backend build; the tables can stay (the app shows the "unavailable" state on errors; FAQ keeps working offline).

## 8. Known limits / follow-ups
- Screenshots are viewable by staff in the admin; players see an "attached" marker but cannot re-open their own screenshot in the app (the app HTTP client caps responses at 512 KB).
- Ticket list in the app shows the latest 20 requests (no "load more").
- `OS43_ADMIN_OPENAPI.json` was not regenerated; the support contract is documented here and in the live `/api/v1/openapi.json` (non-production).
- The MZG Studio contract file is maintained by hand (the generator expected count was already out of date before this change).

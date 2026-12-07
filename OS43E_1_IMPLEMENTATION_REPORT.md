# OS-43E.1 — LiveOps Ads & Notification Backend Completion

This phase adds the backend capabilities that the OS-43E Studio screens listed as missing. It extends the OS-39 and OS-40 services and the OS-43A admin API in `backend/`. Nothing was deployed, no notification was sent to a real device, and no production reward or player data was touched.

## Audit: what already existed

| Requirement | Before OS-43E.1 | Result |
| --- | --- | --- |
| Versioned ads policy, validated placements and frequency | `ads` live-config domain with draft, preview, publish, rollback; floors from OS-39 | Reused |
| Daily reward limits | `rewarded_daily_limits` may lower the per-type cap | Reused |
| Configurable reward amounts | Fixed in code (`AD_REWARD_RULES`) | **Added** `rewarded_amounts` (may only lower) |
| Idempotent reward processing, SSV replay protection | Serializable transaction, unique request and provider IDs, `SSV_REPLAY_CONFLICT` | Reused |
| SSV transaction inspection | Aggregates only | **Added** `GET /ads/transactions` |
| Verification failure metrics | Rejections were thrown and lost | **Added** `AdSsvRejection` table and `GET /ads/ssv-failures` |
| Reward reconciliation | Purchases only | **Added** `GET /ads/reconciliation` |
| Ads emergency kill switch | None | **Added** `POST /ads/kill-switch` |
| Client compatibility tracking | None | **Added** `GET /ads/compatibility` |
| EN/TR templates | Code-only catalog, `editable: false` | **Added** versioned `templates` domain, used at dispatch |
| Safe template variables | Placeholder substitution only | **Added** validation: known placeholders, lengths, no URLs or markup |
| Configurable automated policies, retention automation | `NOTIFICATION_*` env only | **Added** `notifications` domain: tighter caps and per-type pause |
| Campaign scheduling, audience preview, allowlisted test sends, pause and cancel | OS-40 and OS-43A | Reused |
| Campaign expiration | Outbox-row TTL only | **Added** campaign `EXPIRED` transition |
| Worker execution history | Logs only | **Added** `NotificationWorkerRun` and `GET /notifications/worker-runs` |
| Retry and dead-letter inspection | DEAD rows were not visible | **Added** `GET /notifications/outbox` and `POST /notifications/outbox/{id}/retry` |
| Quiet hours and frequency limits | Enforced per player under a row lock | Reused; the live policy can only tighten them |
| Notification kill switch | `POST /notifications/kill-switch` | Reused |

No second scheduler, worker, outbox or delivery path was added. Templates and policy are applied inside the existing `PushService.dispatch`. Versioning reuses `LiveConfigService` and the `LiveConfigVersion` table.

## Changes

**Ads** (`src/monetization`, `src/admin`)
- `rewarded_amounts` in the `ads` domain lowers the SSV payout per reward type (1 up to 25 or 50). The ledger, wallet and grant row all use the same amount inside the existing serializable transaction. A larger or invalid value is rejected at validation and ignored at runtime.
- Every rejected SSV callback (bad signature, unknown key, expired, unknown ad unit, bad user or custom data) is recorded as `{code, adUnit}` only. No user ID, signature or custom data is stored. Rows older than 90 days are pruned on write. A failed metrics write never changes the callback's response.
- Kill switch: on publishes a new `ads` version with banner, interstitial, rewarded continue, double score, shop and daily bonus all off, `placements: []` and `kill_switch: true`, keeping other settings. Off rolls back to the newest version without `kill_switch`. Both are audited (`ADS_KILL_SWITCH_ON` / `_OFF`). SSV stays on so ads already watched still pay. Consent, Remove Ads and the competitive gates in the client are untouched because remote config can only turn surfaces off.
- Reconciliation lists GRANTED rows with no `ad:{requestId}` ledger entry and rewarded-ad ledger entries with no GRANTED row (30 days, 100 each).
- Compatibility reports the published version and minimum client version against 30-day device app versions. The version a client actually applied is marked `unavailable` because clients do not report it.

**Notifications** (`src/notifications`, `src/admin`)
- `templates` domain: `{overrides: {TYPE: {en, tr}}}` for automated types. Validation requires both locales, 1–160 characters, only placeholders present in the code template, and no URLs, markup or control characters. Destinations, deep links, categories and TTLs stay fixed in code, so no arbitrary link can be published. `catalog.render` takes the published override, otherwise the code text.
- `notifications` domain: `max_daily_reminders`, `max_weekly_engagement` and `min_interval_hours` can only tighten the `NOTIFICATION_*` values. `automations: {TYPE: false}` pauses daily rewards, challenge, friend, duel, season and `RETENTION_DAY_*` messages; such rows finish as `SKIPPED / AUTOMATION_DISABLED`.
- Worker history: a `NotificationWorkerRun` row is written only for ticks that processed rows, had hook errors or failed. History is pruned after 30 days.
- Dead letters: the outbox list returns metadata only (no payload text, no tokens). Retry moves one unexpired DEAD or BLOCKED row back to PENDING with a conditional update, so concurrent retries cannot double-queue it. It is audited (`NOTIFICATION_RETRIED`).
- Campaign `EXPIRED` from SCHEDULED, ACTIVE, PAUSED or COMPLETED stops pending rows like cancellation and is recorded through the existing transition audit.

**Security**
- RRADMIN1 authentication, idempotency and append-only audit logging are reused for every new route; each route declares a permission (default deny is tested).
- New permissions: `ads.read` (no `ANALYTICS_VIEWER`, because transactions include player IDs), `liveconfig.notifications.write` and `liveconfig.templates.write` (SUPER_ADMIN and MARKETING_MANAGER). The kill switch reuses `liveconfig.ads.write`; retry reuses `notifications.campaign`.
- No query accepts SQL or free-form filters; all list endpoints are bounded (≤100 rows) and enum- or pattern-validated.

## Migration

`prisma/migrations/20261211120000_os43e1_liveops_ads_notifications` is additive: it creates `NotificationWorkerRun` and `AdSsvRejection` with their indexes. No existing table, column or row changes.

## API contract

Updated: `OS43_ADMIN_API_CONTRACT.md`, `OS43_ADMIN_OPENAPI.json` (8 new operations, `EXPIRED` campaign status, two new config domains), `OS43_ADMIN_PERMISSION_MATRIX.md` and `OS43_LIVEOPS_CONFIGURATION_SCHEMA.md`. All changes are additions, so existing MZG Studio gateway calls keep working unchanged.

The new routes are **not yet reachable from Studio**. The Studio contract generator (`scripts/generate-reflex-rush-contract.mjs`) pins the allowlist at 95 operations and refuses to regenerate until someone reviews the change. Adopting these routes in the Studio UI needs that review and the pin raised to 103.

## Test results

All runs are local. Database tests use `backend/test/run-isolated.sh`, which creates a throwaway PostgreSQL and Redis in a temp directory.

| Suite | Command | Result |
| --- | --- | --- |
| Build and unit tests | `cd backend && npm test` | 102 passed, 0 failed |
| Isolated PostgreSQL/Redis e2e | `cd backend && LC_ALL=en_US.UTF-8 sh test/run-isolated.sh` | 50 passed, 1 skipped (the opt-in push load test) |
| Fresh install, drift, populated upgrade, backup/restore | `cd backend && LC_ALL=en_US.UTF-8 sh test/migration-fresh.sh` | Passed; "Prisma datamodel drift: none" |
| MZG Studio gateway (unchanged) | `pnpm --filter @mzg/api test` | 28 passed, 1 skipped |
| MZG Studio Playwright (unchanged) | `cd apps/admin && npx playwright test` | 34 passed |

New coverage:
- **Unit:** validation for the notification policy, templates (unknown variable, URL, `www.`, length, missing locale, free-text types, unknown fields) and ad amounts. SSV payout lowered to 10 while a raise to 9999 is ignored. Rejections are recorded by code with only `code` and `adUnit`, and a failing metrics write leaves the callback's answer unchanged. Migration order is pinned.
- **Worker e2e (real PostgreSQL):** a published TR override is the text sent while the destination stays fixed. A paused automation finishes as `AUTOMATION_DISABLED`. A tick that did work writes one history row and an idle tick writes none.
- **Admin e2e over HTTP with RRADMIN1:**
  - Ads: transactions are filtered by player and provider transaction ID, and denied to `ANALYTICS_VIEWER`. Reconciliation is consistent, then flags an injected orphan grant. SSV failures are counted.
  - Kill switch: denied to the viewer. On keeps unrelated settings, a second press returns `changed: false`, and off restores the exact previous payload. Both are audited.
  - Templates: an unsafe draft fails preview and publish (422). `GAME_ADMIN` is denied the templates domain. A valid override is published and shown.
  - Policy: published and visible in settings.
  - Dead letters: the outbox omits payload. Retry is denied to `PLAYER_SUPPORT`, re-queues once, refuses a second retry and is audited once.
  - Campaigns: a scheduled campaign expires and cannot be activated afterwards.

The Godot client was not changed, so the Godot suites were not re-run for this phase.

## Configuration requirements

- No new environment variables. Existing `NOTIFICATION_*` values stay the ceilings; `FEATURE_ADMOB_SSV`, `FEATURE_REWARDED_ADS` and `ADMIN_TEST_PLAYER_IDS` are unchanged.
- Until something is published, the new domains are version 0 (empty), so behaviour is identical to the previous release.

## Deployment instructions (do not run without approval)

1. Back up the database as in `OS43H_BACKEND_DEPLOYMENT.md`.
2. Deploy the backend build, then apply the migration:

```bash
cd backend && npx prisma migrate deploy --schema prisma
```

3. Check `GET /api/v1/health/ready`, then as SUPER_ADMIN: `GET /admin/ads/reconciliation` (expect `consistent: true`), `GET /admin/notifications/outbox?status=DEAD` and `GET /admin/config/templates` (expect version 0).
4. Rollback: redeploy the previous image. The two new tables can stay in place (nothing old reads them); no data migration needs reverting.

## Remaining limits

- Client-side ad requests, impressions, fill rate, eCPM and revenue remain unavailable on the server and are still reported as such.
- Clients do not report the ads policy version they applied, so compatibility shows device app versions only.
- SSV rejection history starts at this deployment.
- Studio does not call the new routes yet; see the allowlist note above.
- Not verified on staging or with real devices; quiet hours and retention stage timing are still deployment-only settings.

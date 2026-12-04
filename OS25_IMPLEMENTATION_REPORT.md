# OS-25 — Production Hardening, Integration & Release Readiness

## 1. Executive Summary

OS-25 hardens Reflex Rush for store release without shipping new game modes. Audit of OS14–OS24 vs code produced `OS25_RELEASE_AUDIT.md`. Safe P0/P1 gaps were fixed: Android package id alignment, purchase revoke + RTDN OIDC, push outbox/preferences/device lifecycle, Android native share + deep-link parsing, ad placement for competitive scenes, backup checksum/retention, additive indexes, and regression fixes. **Production was not deployed. Feature flags were not flipped. No live season was activated. No fake FCM/APNs success was claimed.**

**Final decision: NO-GO for production store release** until iOS IAP, real push credentials, device/sandbox validation, and signed App Links fingerprints are completed.

## 2. Initial Audit

See `OS25_RELEASE_AUDIT.md`. Key mismatches: iOS StoreKit absent; push delivery deferred; native share deferred in OS-22; revoke/RTDN OIDC incomplete; ads leaking into competitive hubs; backup weak.

## 3. P0 / P1 / P2 / P3 Findings

Documented in the audit. Highlights:

- **P0:** iOS IAP, FCM credentials, physical device/store sandbox, deep-link cert fingerprints, iOS native plugin binary
- **P1 (fixed):** package id, revoke, RTDN OIDC, push outbox, Android share, ad placement, seasons e2e flake, SC refund policy
- **P2:** backup, indexes, quiet-hours TZ nuance, editor-import hang in agent env
- **P3:** Crashlytics, redesign, local daily reminder OS job

## 4. Fixed Issues

| Area | Change |
|---|---|
| Android package | `export_presets.cfg` → `com.mzglabs.onesecond` |
| Ads | `AdPlacementPolicy.HIDDEN_SCENES` includes competition/friends/duels/season/onboarding/tutorial |
| Purchases | `PurchaseGrantService.revoke` + internal controller; no wallet clawback for consumable SC |
| MZG RTDN | OIDC JWT verification + Play Developer API re-verify before revoke enqueue |
| Push | `PlayerDevice` push fields, `PushOutbox`, drain/retry/dedupe, prefs API, season/duel/social enqueue |
| Share | Android `shareText` ACTION_SEND; `ShareService` autoload; EN/TR strings |
| Deep links | Parse/navigate for friend/duel/daily/season/profile; no auto-accept/purchase |
| Backup | Compressed dump + SHA-256 + retention; restore to `restore_*` only; `deploy.sh` pre-migrate backup |
| Perf indexes | Migration `20261204210000_os25_push_indexes` |
| Seasons e2e | Deterministic `season_number` ordering; cancel clash season; cleanup push tables |
| Client push | `OnlineService.register_push_device` / prefs / unregister on sign-out |
| Edge grants | `nginx.conf.example` proxies `/internal/v1/` (allowlist-ready) for MZG grant/revoke |
| IAP client | MZG entitlements fallback when RR snapshot unavailable (RR remains revoke authority) |
| Seasons API | Public list hides DRAFT/CANCELLED |
| Duels | `DUEL_EXPIRING` push/in-app within 2h of invite expiry |
| Ops templates | `.env.example` includes `PURCHASE_GRANT_SECRET` + monetization flags |
| OpenAPI | Raw JSON disabled in production |

## 5. Remaining Issues

- iOS StoreKit 2 + App Store Server Notifications V2
- Real FCM HTTP v1 delivery (ADC / service account)
- iOS UIActivityViewController plugin binary
- Publish `assetlinks.json` / AASA with real SHA-256 / Team ID
- Play Console / App Store Connect Data Safety, ATT, account deletion store forms (checklist only)
- Physical device lifecycle matrix
- Production load test (forbidden against live VPS)

## 6. Push Notification Integration

Backend:

- `POST /api/v1/notifications/devices` — register/refresh token; detaches token from other players on account switch
- `DELETE /api/v1/notifications/devices/:deviceId` — logout / disable
- `GET/PUT /api/v1/notifications/preferences` — social / duels / daily / seasons + quiet hours + daily reminder hour + timezone
- Outbox drain every 20s; exponential backoff; unique `(playerId, kind, dedupeKey)`; invalid token purge
- Payload sanitizer strips token/secret/password/authorization/receipt keys
- Without Firebase Admin app → status `BLOCKED` / `FCM_CREDENTIALS_MISSING` (**not** reported as success)

Kinds wired: friend request/accept, duel invite/accept/opponent/completed/expiring, season started/ending/completed/reward.

Permission prompting is **not** forced in onboarding (device row may register without token).

## 7. Native Share & Deep Links

- Android: `OneSecondMonetizationPlugin.shareText` → `ACTION_SEND` chooser
- iOS: clipboard fallback until plugin binary exists (**BLOCKED** for native UIActivityViewController)
- Desktop/headless: clipboard
- Deep link host: `https://mzgstudio.com/app/reflex-rush/...` and `reflexrush://...`
- Templates: `mobile/deeplinks/assetlinks.json.template`, `apple-app-site-association.template` (placeholders only)
- Navigation never auto-accepts friends or triggers purchases

## 8. Purchase Verification

Product IDs unchanged:

`onesecond_remove_ads`, `onesecond_premium_themes`, `onesecond_premium_cosmetics`, `onesecond_supporter_pack`, `onesecond_coins_500|1500|4000|10000`

- Android Billing Library **9.1.0** (official Play Billing docs; deprecation window for v9 through 2028)
- Grant remains MZG → Reflex Rush HMAC; client coin/entitlement amounts ignored
- Acknowledge/consume remain server-owned after successful grant
- Restore / pending / cancel / duplicate paths covered by existing unit tests; **store sandbox NOT RUN**

## 9. RTDN & Refund Handling

MZG Studio:

- `authenticateRtdn` prefers `GOOGLE_RTDN_OIDC_AUDIENCE` JWT (iss, aud, exp, optional email allow-list + JWKS verify)
- Legacy bearer secret only when OIDC audience unset
- Notification alone is insufficient — purchase state re-verified via Play Developer API before revoke
- `enqueueRevoke` / `deliverRevoke` HMAC to Reflex Rush

Reflex Rush:

- Idempotent revoke; entitlement revoke when no other active grant provides it
- Consumable SC: **no wallet decrement** (spent SC must not go negative); audit log only

Apple ASSN V2: **not implemented** → iOS refund path BLOCKED.

## 10. Advertisement Validation

- Banner allow-list remains Home / mode select / progression pages
- Hidden: gameplay, ranked, daily, competition, friends, duels, seasons, onboarding, tutorial, shop, settings, results
- Interstitials blocked for zen/ranked/duel/daily/practice
- Remove Ads / Supporter Pack continue to suppress banner+interstitial while allowing opt-in rewarded
- Rewarded + SSV: existing OS12/17 paths; production AdMob IDs must not ship with test units (**store checklist**)

## 11. Security Audit

Reviewed controllers for Firebase ownership, IDOR via AuthGuard player id, rate limits, purchase HMAC, internal revoke auth, admin audit actions, account deletion (`deleteAccount` + Firebase identity delete + deferred retry).

Competitive limitation preserved: human-proof not claimed. Sensitive secrets not logged in this report.

Account deletion: in-app + `DELETE` player API present; store console declarations still required.

## 12. Performance Results

- Additive indexes for Friendship, SeasonPlayerRating, RankedRatingEvent, PushOutbox
- Isolated e2e + unit suites green after flake fix
- Load script: `backend/test/load.cjs` via `OS10_RUN_LOAD=1` on **isolated** API only
- Production load tests: **NOT RUN** (forbidden)

| Scenario | Result |
|---|---|
| 100 / 500 / 1000 concurrent (isolated) | NOT RUN this session (optional; use `OS10_RUN_LOAD=1`) |
| Prod VPS | NOT RUN |

## 13. UI/UX Improvements

No redesign. Share strings EN/TR added. Deep-link navigation reuses existing SceneRouter destinations. Competitive hubs keep ads off to reduce accidental clicks.

## 14. Full Regression Results

| Suite | Result |
|---|---|
| Backend `npm run build` / `tsc` | PASS |
| Backend unit `npm test` | **40/40 PASS** |
| Isolated PG+Redis e2e `test/run-isolated.sh` | **7/7 PASS** (3 consecutive after flake fix) |
| Migration order test | PASS (includes `20261204210000_os25_push_indexes`) |
| Godot script tests (OS09–OS25 subset run directly) | PASS including `os25_share_deeplink`, `os25_ads_placement`, `os24_seasons`, `os22_friends`, `os17_purchases` |
| Full `./tests/run.sh` editor-import path | **NOT RELIABLE** in this environment (hangs after `--editor --import`); script tests used instead — not marked PASS |

## 15. Physical Device Test Status

**NOT RUN** — see `OS25_MANUAL_DEVICE_TEST_PLAN.md`.

## 16. Database Migration Status

Additive migration `20261204210000_os25_push_indexes` ready. Fresh + upgrade path exercised via isolated `migrate:deploy`. **Production migrate not executed.**

## 17. Backup & Recovery

- `infra/production/backup.sh` — custom dump, gzip, SHA-256, umask 077, retention days
- `infra/production/restore.sh` — checksum verify; restore only into `restore_*` DB
- D1 purchase ledger: operational procedure in runbook (Wrangler export); no prod touch
- Pre-deploy backup required before `deploy.sh --apply`

## 18. Production Deployment Plan

Do **not** run in this task. When authorized:

```bash
cd /opt/reflexrush/infra/production
./backup.sh
bash deploy.sh --apply
```

Compose only (API/Postgres/Redis). Host port **3601**. Non-root Dockerfile `USER node` with chown on COPY. Do not expose Postgres/Redis publicly. Do not edit production `.env` from this change set.

## 19. Feature Flag Activation Plan

Flags remain off until ops enables them intentionally. Client must hide/gated screens when flag false (existing OnlineService.enabled checks). Offline local modes must keep working when API down. **No production flag flips in OS-25.**

Suggested order (ops): AUTH → leaderboards/cloud → ranked → daily → friends → duels → seasons → monetization/purchase → ads SSV.

## 20. First Season Launch Plan

Season 01 — Neon Awakening. Use ops CLI only (never migrate-auto-start):

```bash
node dist/seasons/ops-seasons.js create --number 1 --code season_01 ...
node dist/seasons/ops-seasons.js schedule --id <uuid> --starts ... --ends ...   # 30 days
node dist/seasons/ops-seasons.js activate --id <uuid>
```

Verify rewards, ranked ticket binding, RP carry-over for season 1, leaderboards. **Not executed on production.**

## 21. Google Play Readiness

See `OS25_STORE_RELEASE_CHECKLIST.md`. Package `com.mzglabs.onesecond`, version code 3 / name 1.0.2 in presets (confirm before upload). Billing 9.1.0 OK per current Play docs. Data Safety / ads ID / account deletion forms pending human console work. 16 KB page-size: verify on release AAB with official tooling (**NOT RUN**).

## 22. App Store Readiness

**NO-GO** for IAP until StoreKit 2 + server verification + ASSN V2. Privacy Manifest / ATT / TestFlight still required. Bundle id preset: `com.mzglabs.onesecond`.

## 23. Remaining Release Blockers

1. iOS IAP + refund notifications  
2. Real FCM/APNs credentialed delivery test  
3. Device + Play Billing sandbox + TestFlight matrix  
4. Signed App Links / Universal Links published with real cert fingerprints  
5. Store policy declarations completed by human ops  
6. Production migration + backup drill on staging restore DB  

## 24. Final GO / NO-GO Decision

### NO-GO

Android may proceed to **internal testing** after signed AAB + license testers + sandbox purchase pass. Full production / App Store release is blocked on the items in §23.

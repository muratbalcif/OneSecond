# OS-25 — Release Audit

Date: 2026-12-04  
Repos: `muratbalcif/OneSecond`, `muratbalcif/mzgstudio`  
Package: `com.mzglabs.onesecond`  
Production API: `https://reflexrush-api.mzgstudio.com/api/v1`  
Purchase verification: `https://api.mzgstudio.com`

## Method

Compared OS14–OS24 implementation reports against current code (Godot, NestJS, Prisma migrations, Android monetization plugin, MZG Studio purchase/RTDN paths). Classified gaps as P0–P3. Safe P0/P1 items were fixed in-tree; credential/device/store items remain BLOCKED / NOT RUN.

## Report vs code summary

| Report | Claimed | Code status |
|---|---|---|
| OS14/15 ads | Placement + frequency | Present; competitive/onboarding scenes were incomplete → expanded HIDDEN_SCENES |
| OS16 onboarding | Interactive onboarding | Present |
| OS17 purchases | Android Billing + MZG grant | Android PBL 9.1.0 present; iOS StoreKit fail-closed |
| OS18 deploy | Docker Compose production | Present (`infra/production`) |
| OS19 competition | Leaderboards hub | Present |
| OS20/20.1 ranked | Multi-game ranked | Present + tests |
| OS21 daily | Online daily | Present |
| OS22 friends | Friends + in-app notifications | Present; native share deferred → completed in OS-25 |
| OS23 duels | Duels | Present |
| OS24 seasons | Season lifecycle | Present; ops CLI; no prod activation |

## Findings

### P0 — Release blockers

| ID | Finding | Status |
|---|---|---|
| P0-1 | iOS StoreKit 2 / App Store Server API / ASSN V2 not implemented (plugin README fail-closed) | **OPEN** — iOS IAP release blocker |
| P0-2 | FCM/APNs credentials not available in this environment; push drain marks `BLOCKED`/`FCM_CREDENTIALS_MISSING` (no fake success) | **OPEN** — delivery BLOCKED until ADC/FCM configured |
| P0-3 | Physical device / Play Billing sandbox / TestFlight not executed | **OPEN** — NOT RUN |
| P0-4 | App Links / Universal Links fingerprints require real upload + Play App Signing certs | **OPEN** — templates only (no fabricated fingerprints) |
| P0-5 | iOS native share / monetization plugin binary missing | **OPEN** — clipboard fallback only on iOS |

### P1 — Critical functionality

| ID | Finding | Status |
|---|---|---|
| P1-1 | Export preset package id drift risk vs mandated `com.mzglabs.onesecond` | **FIXED** — presets use `com.mzglabs.onesecond` |
| P1-2 | No server purchase revoke path for RTDN refunds | **FIXED** — HMAC `/internal/purchases/revoke` + MZG `enqueueRevoke` |
| P1-3 | RTDN static bearer incompatible with Pub/Sub OIDC push | **FIXED** — `rtdn-auth.ts` OIDC JWT (aud/iss/exp/email) + legacy bearer fallback |
| P1-4 | Push outbox / device token lifecycle incomplete | **FIXED** — schema, API, drain, prefs, dedupe; FCM send only when admin app configured |
| P1-5 | Native Android share missing | **FIXED** — `shareText` ACTION_SEND + `ShareService` |
| P1-6 | Ads allowed on competition/friends/duels/season/onboarding | **FIXED** — placement policy |
| P1-7 | Seasons e2e soft-reset flake (overlapping random season numbers) | **FIXED** — deterministic season_number ordering |
| P1-8 | Consumable SC refund clawback risk | **FIXED** — audit-only revoke; never decrement wallet |
| P1-9 | Nginx example only proxied `/api/v1/` — MZG `/internal/v1/purchases/{grant,revoke}` unreachable at edge | **FIXED** — `nginx.conf.example` locked-down `/internal/v1/` |
| P1-10 | MZG entitlements merge stub unfinished in client | **FIXED** — RR authoritative; MZG fallback map via product catalog |
| P1-11 | Prod `.env.example` missing grant secret / monetization flags | **FIXED** |

### P2 — Important improvements

| ID | Finding | Status |
|---|---|---|
| P2-1 | Backup without checksum/retention | **FIXED** — `backup.sh` / `restore.sh` |
| P2-2 | Deep-link domain files | **PARTIAL** — templates under `mobile/deeplinks/` |
| P2-3 | Quiet hours use UTC hour (timezone stored, full TZ scheduling deferred) | **OPEN** (documented) |
| P2-4 | `./tests/run.sh` `--editor --import` can hang in this agent environment | **OPEN** — script tests PASS when run directly; `OS_SKIP_EDITOR_IMPORT=1` |
| P2-5 | N+1 / index coverage for friends/seasons | **FIXED** — additive `20261204210000_os25_push_indexes` |
| P2-6 | Public `GET /seasons` leaked DRAFT seasons | **FIXED** — public statuses only |
| P2-7 | `deploy.sh` migrated without backup | **FIXED** — pre-migrate `backup.sh` (skip with `SKIP_BACKUP=1`) |
| P2-8 | OpenAPI JSON exposed in production | **FIXED** — raw disabled when `production` |
| P2-9 | `DUEL_EXPIRING` kind missing | **FIXED** — enqueue within 2h of invite expiry (deduped) |

### P3 — Optional

| ID | Finding | Status |
|---|---|---|
| P3-1 | Crashlytics / paid APM | Not added (avoid paid dependency); structured API logs retained |
| P3-2 | Full UI redesign | Out of scope; neon arcade preserved |
| P3-3 | Daily reminder scheduler job | Prefs + kinds present; OS-scheduled local reminder deferred |

## Security limitations (unchanged contract)

Competitive validation cannot cryptographically prove human input. Suspicious scores must not be auto-promoted to public boards without the existing acceptance gates. Client-supplied coin/entitlement amounts are never trusted for grants.

## Decision input

See `OS25_IMPLEMENTATION_REPORT.md` §23 for GO / NO-GO.

# OS-25 — Test Matrix

Legend: **PASS** / **FAIL** / **SKIP** / **BLOCKED** / **NOT RUN**

## Backend

| Case | Result | Notes |
|---|---|---|
| `npm run build` + `tsc` | PASS | |
| Unit tests `npm test` | PASS | 40/40 |
| Isolated PG migrate deploy | PASS | via `test/run-isolated.sh` |
| Upgrade migration order | PASS | includes OS-25 push indexes |
| E2E competition | PASS | isolated |
| E2E daily | PASS | isolated |
| E2E economy | PASS | isolated |
| E2E HTTP readiness/OpenAPI | PASS | isolated |
| E2E ranked abandon | PASS | isolated |
| E2E seasons | PASS | flake fixed (deterministic season numbers) |
| E2E social/duels | PASS | isolated |
| Redis integration | PASS | isolated redis-server in run-isolated |
| E2E without `OS10_TEST_DATABASE_URL` | SKIP | correctly skipped (not reported PASS) |
| Push FCM send | BLOCKED | no ADC / Firebase app in CI |
| RTDN OIDC live Pub/Sub | NOT RUN | needs Google push subscription |
| Prod load 100/500/1000 | NOT RUN | forbidden on production VPS |
| Isolated load (`OS10_RUN_LOAD=1`) | NOT RUN | optional this session |

## Godot

| Case | Result | Notes |
|---|---|---|
| OS09–OS24 script suites (direct `--script`) | PASS | sampled full set earlier + key OS17/22/24 |
| `os25_share_deeplink.gd` | PASS | |
| `os25_ads_placement.gd` | PASS | |
| `./tests/run.sh` full (incl. editor import) | NOT RUN | hangs after `--editor --import` in this env |
| Scene loading / navigation smoke | NOT RUN | depends on full run.sh / device |
| Localization EN/TR share keys | PASS | present in `i18n/*.po` |
| Offline/online transitions | PASS | covered by existing OS10/12 offline + online unit paths |

## Feature coverage (code + automated)

| Feature | Automated | Device |
|---|---|---|
| 30 local mini-games | prior smoke/matrix | NOT RUN |
| Classic/Survival/Marathon/Zen/Extreme/Category | prior suites | NOT RUN |
| Onboarding | os16 | NOT RUN |
| Daily missions / achievements / XP | prior | NOT RUN |
| Local + online daily | os09/os21 | NOT RUN |
| Ranked | os20/os20.1 | NOT RUN |
| Leaderboards global/country/friends | prior + e2e | NOT RUN |
| Friends / Duels / Seasons | os22–24 + e2e | NOT RUN |
| Wallet / cosmetics / shop | os11/os12 | NOT RUN |
| IAP Android | unit + plugin | NOT RUN sandbox |
| IAP iOS | FAIL-CLOSED | BLOCKED |
| Ads placement | os14/os25 | NOT RUN |
| Cloud sync | prior | NOT RUN |
| Push | unit contract tests | BLOCKED delivery |
| Share / deep links | os25 | NOT RUN native chooser |

## Monetization edge cases

| Scenario | Result |
|---|---|
| Duplicate grant idempotency | PASS (prior e2e/unit) |
| Revoke without wallet clawback | PASS (code + contract test) |
| Invalid product/package | covered in grant service | device NOT RUN |
| Refunded purchase RTDN | code path present | live NOT RUN |
| Acknowledge before grant | forbidden by design | device NOT RUN |

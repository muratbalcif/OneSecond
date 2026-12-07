# OS-43B Test Matrix

Tests on December 7, 2026 used the isolated Studio checkout, fixture JWT signing keys, an in-memory Studio D1 adapter, and temporary local PostgreSQL and Redis. The browser suites used intercepted Studio API responses. The gateway integration suite made real loopback HTTP calls to the compiled OneSecond backend.

| Check | Coverage | Result |
| --- | --- | --- |
| Exact RRADMIN1 compatibility | Node HMAC compared against Worker Web Crypto with non-ASCII raw JSON, duplicate query keys, different encodings, and stable outgoing bytes. Real Express guard accepted gateway-signed requests. | Pass |
| Allowlist and replay | All 76 OpenAPI method and route templates checked. Other methods and paths denied. A duplicate wire request reached the real guard and returned `401 ADMIN_REPLAY`. Normal retry used a fresh nonce. | Pass |
| JWT and app-scoped RBAC | Verified issuer, audience, signature, expiry, active Studio account, app-specific grant, endpoint role, live config domain, origin, and CSRF. Existing Studio Viewer write denial remained in effect outside Reflex Rush. | Pass |
| Mutation idempotency | Confirmed browser retry reused the original key and body after a simulated timeout. Real backend returned the prior wallet result and a single ledger entry. The same key with different data was rejected. | Pass |
| Player workflow | Browser search by friend code and confirmed SC adjustment. Real gateway exercised search, detail, wallet and ledger. Existing OS-43A integration also covered additional player sections, wallet concurrency, and suspension. | Pass |
| Season lifecycle | Real gateway exercised draft, localized edit, reward preview, schedule, exact start confirmation, finalize, reward retry, archive, duplicate, cancel and failed-finalization retry. | Pass |
| Existing season | A fixture `season_01` retained the same ID across repeated real gateway reads. Browser displayed the existing season and sent no writes on navigation. | Pass |
| Dashboard and health | Gateway reached backend health. Browser displayed measured, estimated and unavailable responses from fixtures. Existing backend suite covered metric calculation and range validation. | Pass |
| Failure handling and redaction | Unit suite covered timeout, unreachable upstream, invalid response, redirect, safe error code forwarding, headers, credential redaction, and private cache settings. | Pass |
| Studio regression | API suite passed 28 tests total with the opt-in E2E test skipped in the default run. Existing Admin Access test passed. Playwright passed all 8 desktop and mobile-viewport checks covering Reflex Rush, Studio dashboard and legal editor. Existing purchase API tests ran in the API suite. | Pass |
| OneSecond OS-43A backend | Real PostgreSQL and Redis. All 11 subtests passed. | Pass |
| Studio packaging | Admin build, Admin Worker dry run, API Worker bundle dry run, Admin and shared type-checks, and targeted API lint. | Pass |
| Whole Studio API lint/type-check | Existing purchase-module issues in `rtdn-auth.ts` (Web Crypto buffer type), `admin-routes.ts` (unused locals), and `providers/apple.ts` (unused parameters). | Baseline failures |
| Godot repository suite | Ran `./tests/run.sh` from the root. The retry used a writable engine log and skipped editor import. It reached smoke, which stopped the suite with seven failures, matching the count recorded in the OS-43A report. The focused OS-43 results suite passed with zero failures. | Smoke fails, focused pass |
| Cloudflare edge | Real staging Access, deployment bindings and Worker-to-edge connectivity require staging configuration. | Pending |
| Android device | Connected device and installed Reflex Rush package identified. In-game configuration consumption was outside the gateway test and no production app session was opened. | Package check only |
| iOS device | No booted iOS simulator was available. In-game configuration consumption was not exercised. | Pending |

## Reproduce Studio checks

From the MZG Studio root:

```sh
pnpm --filter @mzg/api test
pnpm --filter @mzg/admin test
PLAYWRIGHT_CHANNEL=chrome pnpm --filter @mzg/admin exec playwright test
pnpm --filter @mzg/admin typecheck
pnpm --filter @mzg/shared typecheck
pnpm --filter @mzg/api exec eslint src/reflex-rush src/index.ts src/env.ts
pnpm --filter @mzg/admin build
pnpm dry-run:admin
pnpm --filter @mzg/api build
```

For the real-backend suite, start disposable PostgreSQL and Redis instances on loopback and create a fresh database whose name ends in `_test`. In the isolated OneSecond `backend` directory, run `npm ci`, `npm run build`, and `DATABASE_URL="$OS43B_TEST_DATABASE_URL" npm run migrate:deploy`.

In Studio, set `OS43B_BACKEND_ROOT` to the absolute path of that built backend, `OS43B_TEST_DATABASE_URL` to the disposable database URL, and `OS43B_TEST_REDIS_URL` to the disposable Redis URL. Then run:

```sh
pnpm --filter @mzg/api exec vitest run tests/reflex-rush.e2e.test.mjs
```

The test creates its own signing key and fixture season and player records. Destroy the test database and stop its services afterward. Give the existing OS-43A suite a separate disposable database through `DATABASE_URL` and `OS10_TEST_DATABASE_URL` if running both suites.

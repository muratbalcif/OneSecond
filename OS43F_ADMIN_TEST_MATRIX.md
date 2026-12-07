# OS-43F.2 admin verification matrix

| Check | Evidence | Result |
|---|---|---|
| Gateway allowlist, signatures and error handling | Studio API unit suite passed 28 checks. The contract test checks all 88 method/path combinations, malformed paths, exact query and request-body signing, preserved idempotency, denial, timeouts and secret redaction. | Passed |
| Live backend forwarding | Studio gateway integration calls a real OneSecond instance using disposable loopback PostgreSQL and Redis. Includes a valid signature, replay rejection, AI publication and rollback, reward preview, scheduling replay, frozen definition, cancellation, gateway role denial and persisted audit reasons. | Passed |
| Backend regressions | The isolated OS-40 and OS-43 suites passed 26 checks, including bot retirement, managed challenge expiration/archive and failed reward retry. One optional load check was skipped. | Passed |
| Studio browser regression | 18 Chrome/Playwright checks across desktop and mobile viewports. Covers Istanbul display, UTC draft creation, scheduling confirmation, form lock, analytics-only AI access, and existing player, season, ad and campaign workflows. Browser responses use local fixtures. | Passed |
| Studio build | Admin type check and production-mode bundle generation. | Passed |
| Full Worker type check | Existing purchase RTDN Web Crypto signature typing at `apps/api/src/purchases/rtdn-auth.ts:100` fails with the installed TypeScript types. The gateway-focused tests and live integration passed. | Existing failure |
| OneSecond root regression | Focused Godot LiveOps checks passed (39). The general smoke stage reproduced seven previously documented failures in results, XP and restart navigation. | Existing smoke failures |
| Android and iOS | Studio browser mobile viewport tests passed. Hardware and a compatible Godot client are required for actual app adoption checks. | Pending device verification |

## Reproduce

From Studio, type-check with `pnpm --filter @mzg/admin typecheck` and `pnpm --filter @mzg/api exec tsc --noEmit`. Run `pnpm --filter @mzg/admin build` and `pnpm --filter @mzg/api exec vitest run tests/reflex-rush.test.mjs`. From Studio's `apps/admin`, run `PLAYWRIGHT_CHANNEL=chrome pnpm exec playwright test os43f-management.spec.ts os43e-management.spec.ts reflex-rush.spec.ts`.

For the real gateway integration, build and migrate OneSecond in a disposable environment. Configure `OS43B_BACKEND_ROOT` to its built `backend` directory, and set `OS43B_TEST_DATABASE_URL` and `OS43B_TEST_REDIS_URL` to disposable loopback instances. Run `pnpm --filter @mzg/api exec vitest run tests/reflex-rush.e2e.test.mjs` from Studio. The test refuses databases without a loopback host and a name ending in `_test`.

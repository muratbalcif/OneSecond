# OS-43G.3 admin test matrix

| Check | Evidence | Result |
|---|---|---|
| Admin type check and build | Studio Admin TypeScript and production-mode bundle. | Passed |
| Gateway regression | Studio API Vitest suite verifies the 95 valid combinations, rejects malformed evidence parameters and checks exact signed input, replay, RBAC and error sanitization. | 28 passed, isolated integration executed separately |
| Live gateway integration | Disposable loopback PostgreSQL/Redis and real OneSecond backend. Verified dimensional mini-game output, scoped report evidence, confirmation, signal clearance, idempotent replay and persisted audit history. | Passed |
| Backend admin and notifications | Isolated OS-40/43 suite exercised analytics accuracy, cohort windows, existing admin regressions and notification behavior. | 29 passed, one optional load check skipped |
| Desktop and mobile browser viewports | Chrome/Playwright with local response fixtures. Covered current/prior periods, cohort maturity, formula-safe and bounded CSV, evidence drilldown, exact report-ID confirmation, advisory review, viewer permission restrictions, and older Reflex Rush workflows. | 30 passed |
| Full Worker type check | The unchanged purchase RTDN file at `apps/api/src/purchases/rtdn-auth.ts:100` still fails the installed TypeScript Web Crypto buffer type check. | Existing failure |

The OneSecond root Godot runner also passed 39 LiveOps and 29 analytics checks. General smoke reproduced the seven known gameplay results, XP and restart failures.

## Reproduce

From Studio, run `pnpm --filter @mzg/admin typecheck`, `pnpm --filter @mzg/admin build`, and `pnpm --filter @mzg/api test`. From `apps/admin`, run `PLAYWRIGHT_CHANNEL=chrome pnpm exec playwright test`.

For the live gateway case, build OneSecond, migrate a disposable loopback PostgreSQL database, and start a disposable Redis instance. In Studio, set `OS43B_BACKEND_ROOT`, `OS43B_TEST_DATABASE_URL`, and `OS43B_TEST_REDIS_URL`, then run `pnpm --filter @mzg/api exec vitest run tests/reflex-rush.e2e.test.mjs`. The fixture checks the database and Redis are loopback endpoints and the database name ends in `_test`.

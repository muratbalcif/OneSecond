# OS-43G.1 test matrix

| Check | Result |
|---|---|
| TypeScript build, Prisma generation and clean additive migration | Passed against disposable infrastructure. |
| Backend unit regressions | 99 passed. |
| Full isolated PostgreSQL and Redis backend integration | 46 passed, one optional notification load fixture skipped. |
| Public ingestion and deduplication | HTTP authentication, allowed event acceptance, unknown field rejection, byte limits, Redis rate limits and same-ID replay tested. Concurrent ingestion retains one row per authenticated player/event ID. |
| Sessions, cohorts and game analytics | Isolated Istanbul-time PostgreSQL fixture verifies UTC event boundaries, linked session duration, ordered onboarding conversion, D1 and D3 return, incomplete D7, mini-game repetition, P50/P95, dimension filtering and synthetic bot exclusion. |
| Moderation and authorization | Queue priority/assignment, unrelated evidence denial, scoped run evidence, audited confirmation, warning replay, report notes, permanent suspension confirmation and appeal overturn verified. |
| Competitive integrity | Different-key duplicate and incompatible signed ruleset logged, unauthorized reading refused, audited signal clearance verified, concurrent invalidation reverses the score once, and manual RP replay is stable after removal of the short-lived HTTP receipt. |
| Retention | Bounded pruning deleted a fixture outside the retention window. |
| Root Godot regression | 39 focused LiveOps checks passed. The general smoke stage reproduced seven existing failures involving results, XP and restart navigation. |
| Device and volume coverage | Telemetry delivery on physical Android and iOS devices and production-scale volume remain staging work. |

From `backend`, run `npm test`. For isolated integration, use disposable local PostgreSQL and Redis, migrate the test database, and point `DATABASE_URL`, `OS10_TEST_DATABASE_URL`, and `REDIS_URL` at those instances. Run `npm run test:e2e`. The repo also provides `backend/test/run-isolated.sh`.

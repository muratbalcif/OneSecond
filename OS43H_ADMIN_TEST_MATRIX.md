# OS-43H.2 — Admin Test Matrix

All runs were on 2026-12-07 on a local machine. Database runs used throwaway PostgreSQL 18 and Redis instances on loopback, created in a temp directory and deleted afterwards. No production service was called.

| Area | Command | Result |
| --- | --- | --- |
| Monorepo lint | `pnpm lint` | **Pass** after the eslint fix (previously 5 errors in purchases, which blocked CI and the API deploy workflow) |
| Monorepo type-check | `pnpm typecheck` | Pass |
| Monorepo tests | `pnpm test` | Pass: API 28 passed and 1 skipped by default (the cross-repo e2e below); admin worker 1 passed |
| Monorepo build | `pnpm build` | Pass |
| Gateway unit: RRADMIN1 signature recomputed independently, raw body, query, nonce, actor and role headers | `pnpm --filter @mzg/api test` (`tests/reflex-rush.test.mjs`) | Pass |
| Gateway unit: allowlist, role bindings, domain RBAC, idempotency required, JSON required, timeout, upstream error mapping, secret redaction | same | Pass |
| **Gateway → real OS-43A backend** | `OS43B_BACKEND_ROOT=… OS43B_TEST_DATABASE_URL=… OS43B_TEST_REDIS_URL=… npx vitest run tests/reflex-rush.e2e.test.mjs` | **Pass (1 test).** Covers health, replay rejected (`ADMIN_REPLAY`), player search and detail, idempotent SC grant with replay and `IDEMPOTENCY_KEY_REUSED`, wallet ledger single entry, `season_01` loaded once and not duplicated, full season lifecycle (draft, edit, preview, schedule, start with exact confirmation, finalize, retries, archive, duplicate, cancel), AI config preview, AI-ranked RP false |
| Admin UI (Playwright, desktop and mobile) | `cd apps/admin && npx playwright test` | Pass, 34 tests: Overview metric states, players, seasons and the OS-43C wizard, idempotent retry, ads emergency stop and campaigns, challenges and Istanbul time, analytics CSV, moderation and integrity |
| Route contract scan | Static scan of `operation(...)`, `call(...)` and `useResource(...)` in the workspace | Pass: 74 references, 0 missing from the 95-operation contract |
| Bundle secret scan | `grep` of `apps/admin/dist` for secret names, private keys, `RRADMIN1` and HMAC code | Pass: none found |
| Production config validation and dry runs | `pnpm dry-run:api`, `pnpm dry-run:admin` | Pass. Validator accepted the generated production config; no Reflex Rush value in plain vars |
| Backend LiveOps publish and rollback | OneSecond `backend/test/run-isolated.sh` (OS-43E.1 run) | Pass, 50 passed and 1 skipped: ads, flags, bots, ai, notifications and templates publish, preview, rollback and kill switches |

## Not executed

| Item | Why |
| --- | --- |
| Cloudflare Access login on real hostnames | Needs the production Access applications |
| Worker secrets present in production | Listing them needs production credentials |
| Worker-to-backend connectivity through nginx | The network path is not provisioned yet (see audit blocker 1) |
| Staging deployment | No staging environment was provided |
| Mutations in production | Out of scope by instruction |

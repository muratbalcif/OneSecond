# OS‑43H.1 Regression test matrix

All database and gateway executions used isolated fixtures. Browser tests ran against fixture responses on desktop and mobile viewports. A passing browser case verifies UI behavior; the signed gateway integration independently reached a running Nest API.

| Check | Result | Evidence or remaining scope |
| --- | --- | --- |
| Backend unit and TypeScript | Pass | `npm test` builds Prisma/TypeScript and executes 99 unit tests. |
| PostgreSQL 17 and Redis | Pass, 48 of 48 | Signed admin, RBAC, replay, idempotency, economy, player and season lifecycle, LiveOps, notifications, bots and managed challenges, accounts, analytics, moderation, integrity and regression coverage. Includes the optional notification load run with 100, 1,000 and 10,000 synthetic players and mock providers. Post-commit response persistence failure retains the original wallet idempotency reservation. |
| Migration and backups | Pass | 21 migrations, schema validation, no datamodel drift, fresh-versus-populated upgrade, private checksum-verified backup and isolated restore, no-op redeploy and audit constraints. |
| Worker TypeScript and unit tests | Pass | 28 pass, one live-gateway case skipped in unit mode and exercised separately. Includes existing purchase/RTDN behavior, Access claims, request signing and allowlist, RBAC, response handling and credential redaction. |
| Worker signed gateway integration | Pass | One gateway suite against isolated Nest/PostgreSQL/Redis. Includes existing season, signed request fidelity and mutations limited to fixtures. |
| Studio browser | Pass | 30 Playwright cases across desktop and mobile layouts, including wallet actions, season read, advertisements, campaign controls, challenge configuration, analytics exports, moderation and integrity review. |
| Production edge and image | Pending release gate | Installed Nginx, trusted gateway ingress, Docker image build/recreate, time-bounded migration and installed service health on an approved staging host remain unverified. |
| Godot headless | 69 scenarios passed across the suite and focused reruns | 65 passed in the full runner log. Main smoke, EN/TR UI redesign, OS‑27 result-session contract, and OS‑29 shop preview passed in dedicated reruns. The suite covers 39 LiveOps checks and 29 analytics checks. Reverified 1,740 mini-game/difficulty/duration combinations after the Stop the Bar fix. |
| Android offline debug APK | Pass | Built with synthetic Firebase configuration and cached Gradle dependencies. Verified packaged IDs, API levels, ABIs, permissions and local debug signature. |
| Store, provider and device behavior | Pending release gate | Real SSV and push provider traffic, signed Android AAB, Android/iOS physical tests and native deep-link behavior require approved staging credentials and devices. |

Run backend tests with `cd backend && npm test`. For E2E, provision loopback-only PostgreSQL 17 and Redis, export fixture `DATABASE_URL`, `REDIS_URL` and `OS10_TEST_DATABASE_URL`, migrate, then run `npm run test:e2e`. Run Godot with `./tests/run.sh` using a disposable profile and loopback-only API fixture. The scratch project must include the default audio bus layout and the backend feature registry referenced by cross-layer assertions. Initial fixture omissions were diagnosed with separate reruns. Keep filesystem and network failures visible. See the Android checklist for device-only work.

The main smoke still logs 66 CanvasItem and 136 ObjectDB cleanup warnings at headless process exit, consistent with the earlier audit run. The checks passed after fixing fixture inputs. Measure memory and repeated navigation on physical devices before signing off the release.

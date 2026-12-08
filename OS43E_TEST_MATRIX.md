# OS-43E Test Matrix

Verification on December 7, 2026 used a local Studio build, browser fixtures, and disposable PostgreSQL and Redis instances bound to loopback. No production campaign, configuration publication, or provider send was performed.

| Check | Evidence | Result |
| --- | --- | --- |
| Studio browser | Four OS-43E scenarios on desktop and mobile Chrome viewports covered emergency ad draft, preview, publish, rollback, audience preview, exact campaign confirmation, wizard payload, unsupported variables, and read-only RBAC. Existing dashboard, legal editor and Reflex Rush tests also ran. | 16 passed |
| HMAC, Access and RBAC | Existing Studio API suite covered signature compatibility, exact bytes, nonce generation, roles, origin, anti-CSRF, upstream errors, idempotency forwarding and redaction. Admin Worker Access test passed separately. | 28 API tests passed and one worker test passed |
| Backend HTTP and worker | OS-43A and OS-40 integration suites used disposable databases and the existing mock push provider. Covered invalid audience fields, current same-actor preview, stale preview after schedule or pause, exact-name confirmation, idempotent activation, QA allowlist, no real sends, concurrent enqueue, cancellation, and transition audit. | 23 passed and one optional load scenario skipped |
| Gateway to backend | Studio's Web Crypto signer connected to the real OS-43A guard over loopback. Replay, idempotency and existing player and season operations passed. | Passed |
| Ad policy | Backend integration verified invalid policy rejection, publish, stale draft rejection, new-version rollback, and public config readback. Browser tests verified the emergency stop composes a draft and requires a separate confirmed publish. | Passed |
| Delivery safety, templates and SSV | Backend unit checks exercised opt-in, quiet hours, cap enforcement, destination and audience validation, authorization, and verified SSV grants and duplicate callback protection. | 29 passed |
| Build | Studio admin type-check, lint, build and Wrangler dry run. OneSecond backend Prisma generation and TypeScript build. | Passed |
| Godot | Ran `./tests/run.sh` at the OneSecond root. The suite passed all 39 focused LiveOps checks and stopped at the seven general smoke failures previously reported on this checkout. | Focused pass and existing smoke failures |
| Android | Browser rendered the Android notification preview and the worker was exercised with mock QA devices. No staging APK was installed and no real push or ad presentation was attempted. | Staging device verification pending |
| iOS | Browser rendered the iOS notification preview and iOS audience selection. APNs delivery, opt-in and applied ad version still require a staging build and test installation. | Staging device verification pending |

## Reproduction

From Studio, run `pnpm --filter @mzg/admin typecheck`, `pnpm --filter @mzg/admin lint`, `pnpm --filter @mzg/api test`, and `PLAYWRIGHT_CHANNEL=chrome pnpm --filter @mzg/admin exec playwright test`.

From OneSecond's isolated backend, build and migrate a fresh local database, set `DATABASE_URL`, `OS10_TEST_DATABASE_URL`, and `REDIS_URL` to disposable instances, then run:

```sh
node --test test/os43-admin.test.cjs test/os40-notifications.test.cjs test/admob-ssv.test.cjs
node --test --test-concurrency=1 test/os43-admin.e2e.cjs test/os40-notifications.e2e.cjs
```

For end-to-end device verification, use an allowlisted QA account and staging endpoints on Android and iOS separately. Verify the actual notification, deep-link navigation, and OS-43D diagnostics after ad publication, offline startup and rollback.

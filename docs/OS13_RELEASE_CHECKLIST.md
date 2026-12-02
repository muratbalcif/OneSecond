# OS-13 Release Checklist

Status recorded 2026-11-30. This checklist records executed evidence and release
checks that still require a physical device, store sandbox or production access.

## Automated checks

- [x] Set the engine frame cap to 60 FPS so high-refresh displays do not render
  unnecessary frames. The smoke suite asserts this configuration; real-device
  frame pacing still requires profiling below.
- [x] Godot 4.7.2 headless import, bootstrap and `./tests/run.sh` completed with
  exit code 0. Includes the 30-game catalog, six modes, 1–5 second durations,
  TR/EN UI and responsive viewport cases, save/migration recovery, rewards,
  deterministic generation, a 1,235-case game/duration/level matrix, 1,200
  session transitions, and a 1,500-event feedback stress pass.
- [x] Backend `npm run lint`, `npm test` and Prisma client generation passed.
- [x] Backend `./test/run-isolated.sh` applied all four migrations to temporary
  PostgreSQL and ran all four e2e tests with temporary Redis: 4 passed, 0
  failed, 0 skipped.
- [x] The isolated backend load check completed 1,000 loopback readiness
  requests at concurrency 100 with 0 failures (p50 11.03 ms, p95 30.71 ms,
  p99 40.22 ms on this workstation). This is a local baseline, not a production
  capacity or mobile performance claim.
- [x] Backend unit tests: 10 passed, 0 failed.
- [x] `npm audit` and `npm audit --omit=dev`: 0 reported vulnerabilities after
  the OS-13 dependency updates.
- [x] Gitleaks scan of the Git history found no credentials. The ignored local
  `mobile/firebase/google-services.json` is a client Firebase config and was
  not staged; Gitleaks recognizes its API key pattern, so verify the key's API
  and app restrictions in Google Cloud Console before release.
- [x] `git diff --check` clean.
- [x] Godot Android debug APK export completed for
  `com.mzglabs.onesecond` (before the Reflex Rush rename to `com.mzglabs.reflexrush`).

## Device and release checks

- [ ] Android device run. No Android device was attached during OS-13 QA.
- [ ] iOS device run on the paired iPhone, including current branch build,
  cutout-safe layout, touch, background/resume, and save persistence. Export
  reached Xcode archive but signing stopped because the configured Apple team
  account and matching development provisioning profile are unavailable.
- [ ] Profile sustained 60 FPS and frame pacing on physical Android and iOS.
  Headless stress results do not establish device frame rate.
- [ ] Verify haptics, audio focus, ad callback lifecycle and store purchase
  restoration in native sandbox builds. Existing OS-12 providers remain
  fail-closed until native SDK and publisher setup is available.
- [ ] Verify Firebase client API key restrictions for Android package plus
  signing certificate and iOS bundle ID; do not ship service-account files.
- [ ] Review store signing, privacy disclosures, crash reporting, release
  build settings and publisher credentials with the release owner.

## Dependency changes

- NestJS packages are pinned to 11.2.12 and Swagger to 11.4.8.
- Firebase Admin is pinned to 14.5.1; the backend's declared Node.js minimum is
  22 or later.
- Prisma remains on 6.19.0. Scoped `@prisma/config` overrides keep patched
  `deepmerge-ts` 8.0.2 and API-compatible `effect` 3.22.5. Prisma client
  generation, build, unit and database-backed e2e tests passed with these
  overrides. Treat Prisma upgrades as a point to re-verify the override set.

## OS-13 exit decision

Automated project and backend checks pass. OS-13 can proceed to review, but a
mobile release must wait for physical-device FPS/lifecycle checks and Firebase
key restriction verification above. No ads, purchases, network services or
production deployment were enabled by this phase.

# OS-13 Performance, Security & QA Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Harden the existing OneSecond project against verified dependency risks, replay/account-isolation issues, and lifecycle regressions while preserving current gameplay and architecture; document measurable QA gates.

**Architecture:** Keep gameplay local and deterministic. Keep network, authentication, ad and store work outside active rounds. Use the existing NestJS authentication, validation, idempotency and transaction boundaries; use existing GDScript test runners and typed domain services. Do not add dependencies or enable monetization.

**Tech Stack:** Godot 4.7.2 typed GDScript, NestJS 11, Prisma, PostgreSQL/Redis, npm lockfile.

## Repository Findings

- Baseline `HOME=/tmp/onesecond-os13-tests ./tests/run.sh` exited 0. It covers the 30 microgames, six modes, five timed durations, save migrations, OS-11/12 economy and UI, and a 1,235-case prepared-game matrix.
- Backend `npm run lint`, `npm test` passed (10 tests). `npm run test:e2e` ran four tests but skipped all because DB/Redis are not configured in this environment.
- `npm audit` reports 21 advisories: 11 high and 10 moderate across Nest packages/transitives, Firebase Admin transitive packages, and Prisma CLI dependencies. The report recommends safe-minor Nest updates, a major Firebase Admin update, and a major Prisma update; compatibility must be verified before changing majors.
- Physical iOS device is paired and can run the app. Android and iOS performance/visual checks require real-device instrumentation; headless tests alone cannot prove stable 60 FPS.
- Existing uncommitted `export_presets.cfg` change sets Murat’s Apple Team ID. Preserve it. Do not stage unrelated `.idea/caches/`, OS-11 plan, or Python cache files.

## Implementation Tasks

### Task 1: Capture security and performance baselines

**Files:** `docs/TESTING.md`, `docs/SECURITY.md`, new `docs/OS13_RELEASE_CHECKLIST.md`

- [ ] Run Godot tests, backend lint/build/unit tests, configured E2E tests where available, and npm audit.
- [ ] Inspect API validation, token refresh/sign-out generation handling, per-player authorization, duplicate grants, ranked ticket replay, save recovery, and background cancellation.
- [ ] Record which physical-device checks cannot be measured here; do not claim 60 FPS without profiler evidence.

### Task 2: Fix and lock down verified dependency advisories

**Files:** `backend/package.json`, `backend/package-lock.json`, backend test files if compatibility regressions are found.

- [ ] Update affected NestJS 11 packages to patched compatible releases.
- [ ] Update Firebase Admin only after checking Node 22 compatibility and compiling/testing the existing auth adapter.
- [ ] Avoid a Prisma major migration unless the advisory cannot be mitigated safely within the current major. If unavoidable, isolate the schema/client migration and fully test migrations and E2E behavior.
- [ ] Add no dependency. Re-run `npm audit`, build, lint, unit and configured E2E tests.

### Task 3: Close confirmed runtime/security gaps with regression tests

**Files:** targeted `services/online/*`, `backend/src/*`, and corresponding tests only where a reproducible issue is found.

- [ ] For each code fix, add a test first, run it to confirm the expected failure, implement the minimum fix, and rerun the test.
- [ ] Preserve authenticated player scoping and server-side authority for XP, SC, ad rewards, purchases and cosmetics.
- [ ] Verify duplicate/stale online replies cannot mutate a signed-out or switched account; verify retries preserve idempotency.
- [ ] Keep online calls, ads and purchases outside active gameplay.

### Task 4: Verify gameplay, stability and save invariants

**Files:** `tests/run.sh`, tests added only for gaps, `docs/TESTING.md`.

- [ ] Run all 30 microgames across the six modes and 1–5 second settings using existing seeded suites.
- [ ] Verify migration/corrupt-save recovery, stale callbacks, backgrounding, reward/purchase restore boundaries, localization, responsive UI and accessibility.
- [ ] Add a deterministic regression only for any uncovered, evidenced failure; avoid duplicate test infrastructure.

### Task 5: Document release readiness and deliver

**Files:** `docs/OS13_RELEASE_CHECKLIST.md`, `docs/TESTING.md`, `docs/SECURITY.md`, `README.md` if links need updating.

- [ ] State automated coverage, dependency audit results, and physical Android/iOS blockers separately.
- [ ] Run final Godot and backend verification, `git diff --check`, and inspect staged paths.
- [ ] Commit OS-13 changes, push `feat/os-13-performance-security-qa`, create a draft PR, and leave it unmerged.

## Verification Commands

```sh
HOME=/tmp/onesecond-os13-tests ./tests/run.sh
cd backend && npm run lint && npm test && npm run test:e2e
cd backend && npm audit
git diff --check
```

## Known Constraints

- E2E tests skip unless PostgreSQL and Redis are available; use `backend/test/run-isolated.sh` when its container prerequisites are available.
- Static/headless checks do not establish 60 FPS, memory behavior under extended play, hardware haptics, or store/mediation SDK behavior on Android/iOS.
- Existing native ad and purchase providers remain disabled and server verification fail-closed.

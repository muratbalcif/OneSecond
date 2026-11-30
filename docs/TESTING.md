# Testing

Run `./tests/run.sh` with Godot 4.7.2. The runner imports the project, boots the configured main scene, runs the smoke scene, then starts another process to verify the persisted score and language. Test writes use a temporary directory.

Coverage includes valid and invalid phase transitions, the precise timeout boundary, pause/resume, seeded eligibility and selection, save replacement, preference fallbacks, corrupt data recovery, future version preservation, menu and settings routes, early input, touch success, duplicate and stale outcomes, timeout, game-over payload, and restart.

Headless layout and injected events do not verify mobile safe areas or native touch dispatch. On Android and iOS, launch a signed development export, verify the layout around cutouts, tap through every screen, background during countdown and active play, resume, and relaunch after setting a new high score.

## Classic microgames

`tests/microgames.gd` exercises the original ten definitions through the production round controller with a manually advanced clock. It checks metadata, deterministic selection and generation, wrong and correct outcomes, repeated and stale signals, emulated mouse filtering, exact deadline rejection, and release of replaced scenes. Focused tests cover the four swipe directions, mouse and keyboard input, touch ownership, invalid gestures, moving target bounds and hits, timing zone reachability, and 1,000 missing-number seeds.

The layout checks mount the gameplay scene in headless viewports at the canvas sizes corresponding to 720×1280, 1080×1920, 1080×2400, 1170×2532, and 1440×3200. Each size exercises all thirty games in English and Turkish. Native device QA should also measure frame pacing around 60 FPS, verify no touch cancellation leaks across app interrupts, and check recognition and visual cue readability on real displays.


`tests/advanced_microgames.gd` tests the ten additions through the round controller and runs 1,000 seeds per procedural definition, comparing two independently prepared scenes per seed. It verifies answer uniqueness, arithmetic, object spacing, pair and arrow uniqueness, and safe lane selection. Fake clocks cover exact expiry ordering, one-time Don't Tap scoring, the extended memory countdown, and preview visibility across suspension. The suite also exercises physical touch ownership, emulated mouse rejection, multi-tap release ordering, and Escape Gap tween cancellation.


## Complete catalog

The `tests/os042_*.gd` suites use controllable monotonic clocks for hold windows, drag ownership, dodge collisions, gravity endpoints, flash appearance, and rule transitions. They cover real input event types, off-arena releases, emulation filtering, multitouch capability and its desktop chord, and pause cancellation. Each procedural generator runs against 1,000 seeds. The headless stress check creates and disposes 1,200 rounds, validates each definition's deadline policy, flushes deferred frees, and checks weak references and the scene host for retained instances.

On Android and iOS, verify touch indices with two real contacts, motion leaving the arena, USB or wireless input as applicable, safe-area insets, and background/resume during every gesture type. Profile sustained play on both platforms to measure frame pacing.


## Duration and difficulty matrix

`./tests/run.sh` launches a separate matrix process for the eligible combinations of 30 games, five durations and ten levels. The matrix prepares, validates, starts and disposes each scene and checks weak references for release. The main suite retains the 1,200-round stress test and 1,000-seed generator checks, including six new modifier variants.

Fake-clock tests exercise each exact deadline, suspension at each duration, no-input completion, reaction cues and bounded invalid challenge retries. Navigation and storage tests verify profile migration, record isolation, persisted selection and Play Again. Balance tests cover the ten thresholds, seeded weighted selection, capability filters, bounded analytics, hysteresis and streak milestones.

## OS-06 UI verification

The headless suite checks all 30 arenas and the main UI routes in both languages at 360×640, 390×844, 412×915, 540×960, 720×1280, 1080×1920, 1080×2400, 1170×2532 and 1440×3200. UI screen tests simulate safe insets, replay or skip the tutorial, exercise Android Back notifications, and verify confirmation, record detection, and preference persistence. Godot Compatibility desktop captures record ten representative views in each language. [Screenshots](screenshots/os-06/README.md)

OS-07 tests verify cue priority, stale and duplicate outcome rejection, adapter-based haptic protection, warning cooldown, settings persistence, visual cancellation, genuine duration-boundary scoring and a separate 1,500-event feedback stress pass. Profile 60 FPS and test audio and vibration on physical Android and iOS devices.

OS-08 uses fake monotonic clocks for life deductions, pause/resume, Marathon deadline precedence and final-round feasibility, and Zen retry and intrinsic timing. The script also runs an independent 1,200-session stress pass with cleanup checks, record migrations, and six real menu/configuration routes.

## OS-09 progression

The runner adds progression-domain, daily generator and save-migration scripts.
The smoke scene opens every progression page in English and Turkish, launches a
daily challenge through the shared engine, exercises XP from actual gameplay,
and reloads the profile in a second Godot process.

The daily suite injects UTC and monotonic clocks, compares 1,280 partition cases
and prepares 400 actual tasks. It drives a ten-round run through mixed successes
and timeouts, duplicate callbacks, an app pause and a UTC midnight rollover.
The migration suite checks version 3 records and preferences, failed-write
rollback, and protection of future profile and progression versions.

Verified with Godot 4.7.2 using `./tests/run.sh`. Headless import and boot
completed. The existing phases reported 726 passing assertions and zero
failures, including 1,235 microgame matrix cases and the 1,200-session stress
pass. The dedicated OS-09 checks passed 72 domain, 20 daily and 19 migration
assertions. Android and iOS hardware performance and visuals remain unverified.

## OS-11 cosmetics and economy

`tests/run.sh` also runs the OS-11 catalog, appearance, wallet, purchase,
inventory, rules and save-migration scripts. The catalog suite verifies all
120 stable IDs and resource refs; appearance verifies theme/shape/effect/sound
resource coverage and effect bounds; wallet and purchase suites test duplicate
transactions, daily caps, nonnegative spending, idempotent retries and partial
bundles. Backend `npm test` runs unit/build tests. `backend/test/run-isolated.sh`
starts temporary PostgreSQL and Redis, applies all Prisma migrations, then runs
backend e2e tests including concurrent purchase retries. Device visual and
touch QA is still required.

## OS-12 monetization

The OS-12 suite checks ad/purchase provider contracts, product catalog IDs,
frequency caps, consent fail-closed behavior, offline play, reward callback
idempotency and persistence through JSON, verified entitlements, service
defaults, and the settings/shop UI. Real SDK, mediation, store sandbox,
server-side receipt, SSV signature, and device-lifecycle verification are not
available until native adapters and publisher credentials are added. See
[monetization testing](MONETIZATION_TESTING.md).

## OS-13 performance, security and delivery QA

Run `./tests/run.sh` at the repository root for Godot import, startup, the
30-game/six-mode/1–5 second automated matrix, responsive UI and TR/EN checks,
save recovery, seeded randomness and stress/leak checks. The 2026-11-30 run
completed with exit code 0, including 1,235 eligible game/duration/level cases,
1,200 session transitions and 1,500 feedback events. Headless tests do not
measure device FPS or native app lifecycle.

In `backend/`, run `npm run lint && npm test && npm run test:e2e`, then
`./test/run-isolated.sh` for PostgreSQL/Redis-backed e2e tests. The isolated
runner passed all four backend e2e tests on 2026-11-30; `npm run test:e2e`
without the temporary services skips those four tests by design. Run `npm audit`
and `npm audit --omit=dev` after dependency changes; both reported zero
vulnerabilities after OS-13 updates.

See [OS-13 release checklist](OS13_RELEASE_CHECKLIST.md) for mobile profiling,
native ad/purchase lifecycle, Firebase key restrictions and other device/store
checks that automated tests cannot establish.

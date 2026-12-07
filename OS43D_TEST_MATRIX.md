# OS-43D Test Matrix

Executed December 7, 2026. Godot tests used local configuration fixtures with the production API origin disabled. Backend verification used a disposable PostgreSQL database and Redis on loopback.

| Check | Evidence | Result |
| --- | --- | --- |
| Publish and rollback | OS-43A HTTP integration exercised draft validation, publish, rollback as a higher version, the real public `GET /api/v1/config` snapshot, and the notification kill switch. | 11 subtests passed |
| Startup, resume and intervals | The Godot harness drove OnlineService discovery, foreground refresh, throttled duplicate refresh, and timer-driven failure through an injected HTTP fixture. The focused suite passed all 39 checks. | Passed |
| Offline and version compatibility | Covered origin-isolated cache, bundled fallback, independent domain errors, incompatible client floors, newer schema rejection, stale publications, and monotonic version rollback. | Passed |
| Mini-game policy | Covered disabled IDs, zero weights, weighted diversity, mode and difficulty restrictions, duration eligibility, empty pools, and policy ownership at gameplay entry. | Passed |
| Competitive integrity | Seeded daily kept its original game and seed. Ranked OS-20.1 and Duel OS-23 suites passed. Client flag ingestion denied AI-ranked RP even when the fixture sent true. | Passed |
| Ad policy and entitlement safety | Covered frequency, first-games grace, monotonic cooldown, enabled placements, live caps, retained counters, Remove Ads, and competitive exclusion. The mock Android bridge exercised blocked preloads and rollback. | Passed |
| SSV and existing rewarded flows | The backend SSV suite verified signed callbacks, replay protection, payout rules, and combined caps. Godot ad-frequency, reward transaction, monetization and purchase suites ran independently. | Passed |
| Full Godot runner | `./tests/run.sh` ran from the repository root. The run used a writable temporary log and skipped editor import on the retry. The general smoke stage reported the same seven failures recorded during OS-43B. | Existing smoke failures |
| Standalone legacy suites | OS-20 Ranked and OS-21 Daily report a `SaveService` autoload compile error under standalone Godot invocation. The same errors reproduced in a clean HEAD copy. The OS-43D seeded daily check passed. | Baseline errors |
| Android | A connected device and its installed Reflex Rush package were verified. The headless Android bridge fixture passed. Device testing of background/foreground delivery, consent and real AdMob presentation still requires a staging build. | Device package check and mocked bridge |
| iOS | No booted simulator was available. Device testing of foreground refresh, offline recovery and consent-gated ad availability still requires a staging build. | Pending |

## Reproduction

Run the focused client suite from the repository root. Use a disposable project profile for broader in-game checks.

```sh
fixture=$(mktemp -d)
ONESECOND_API_BASE_URL=http://invalid.test godot --headless --path . \
  --log-file "$fixture/engine.log" --script res://tests/os43d_liveops.gd -- "$fixture"
```

The default runner invokes the same suite before general smoke. For backend verification, use a fresh migrated database and temporary Redis with `DATABASE_URL`, `REDIS_URL`, and `OS10_TEST_DATABASE_URL` pointed at the disposable instances. Build the backend and run `node --test test/os43-admin.e2e.cjs`. Run `node --test test/os43-admin.test.cjs test/admob-ssv.test.cjs` for pure contract and SSV checks.

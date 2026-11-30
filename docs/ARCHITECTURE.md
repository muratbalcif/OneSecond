# Architecture

## Ownership

`scenes/bootstrap.tscn` requests the main menu through `SceneRouter`. The router defers scene changes and coalesces concurrent navigation requests. It supplies game-over data directly to the incoming scene. Gameplay owns a fresh `GameController`, `GameSession`, `RoundController`, score manager, and seeded selector. Scene teardown cancels the active microgame and destroys the run.

Autoloads handle application lifecycle, navigation, local persistence, preferences, audio, haptics, presentation feedback, localization and progression. The gameplay screen passes lifecycle events into the controller and forwards resolved scoring and progression events to their respective services. The timer and scoring logic run independently.

## Round lifecycle

```text
IDLE → PREPARING → COUNTDOWN → PLAYING → ROUND_SUCCESS → PREPARING
             │                    └──→ ROUND_FAILED → GAME_OVER
             └──→ GAME_OVER
COUNTDOWN and PLAYING can enter PAUSED and resume their suspended phase.
```

A synchronous preparation step builds and mounts the challenge. The countdown has its own monotonic deadline. At the end of the countdown, the controller flushes queued input while the round gate is closed. The play deadline starts after the microgame's synchronous `start()` returns. The controller checks the monotonic deadline before dispatching input and before settling asynchronous outcomes. An event admitted before the deadline can settle synchronously. An event arriving at the deadline is handled after deadline settlement. A round ID and a single settlement gate protect against repeated or stale results, and the score manager also rejects repeated round IDs.

A lost focus or app suspension pauses an active round. Countdown or time budget is frozen, and the player explicitly resumes in the foreground. The microgame subtree is disabled while paused. Existing buffered input is flushed before resuming. The paused menu sits inside the play area, keeping the active challenge geometry stable when it returns.

## Microgame contract

Extend `BaseMiniGame` in a Control scene. Implement `configure(context)`, `prepare()`, `begin_preview()`, `start()`, `submit_input(input)`, `set_suspended(suspended)`, `cancel()`, and `cleanup()` as needed. Call the base implementation when overriding `start()`, `set_suspended()`, and `cancel()`. Preparation and start are synchronous and start must return ready for input. Process gameplay input only through `submit_input()`. Emit results via `finish(result)` or `fail(reason)` during active play. Use translation keys for failure reasons. Stop owned asynchronous work on cancellation and release resources in cleanup.

Declare the scene, unique ID, category, difficulty range, supported input type, and optional duration override in a `MiniGameDefinition`. The context provides the chosen definition, difficulty, round ID, round seed, and a read-only active elapsed time accessor bound to `RoundTimer`. Moving Target and Perfect Timing use this accessor for both animation and hit evaluation. The deadline remains authoritative and suspended time is excluded.

The gameplay screen forwards pointer presses only inside the play area and also forwards releases so a gesture can be discarded when it ends outside the area. `RoundController` filters synthetic input before it reaches the challenge, while Godot can still emulate mouse interaction for navigation buttons. `SwipeRecognizer` owns one contact from press through release and resets on suspension or cancellation. The choice games share responsive grid hitboxes and translated prompts. Scene teardown cancels the microgame, then releases its scene and node-owned connections.

## Deadline policy and preview

`BaseMiniGame.DeadlineOutcomePolicy` defaults to `FAILURE`, which emits `ROUND_TIMEOUT`. Don't Tap uses `SUCCESS_IF_UNTOUCHED` and immediately fails a valid arena press. If it is still active at expiry, the round controller awards success through the same settlement path as other games. Expiry is checked before delivering input, so a tap at or after the deadline cannot change that outcome. `RoundTimer` remains the only active deadline.

`prepare()` builds the challenge and `begin_preview()` exposes its countdown state. The scene waits for the greater of the default countdown and the definition's minimum preview duration. The two memory games set a 1100 ms minimum. Their `start()` hides the reference and exposes answers before the active clock starts. Pausing during countdown preserves the remaining preview budget. Pausing after start preserves the answer set and leaves the reference hidden.

`MultiTapTracker` gives one pointer ownership until release. Double Tap counts a completed press and release on the target. Find the Pair records a valid first selection and requires a separate press on its partner. Suspension drops pending pointer ownership while preserving completed progress. Escape Gap settles on the correct lane press and plays a scene-owned feedback tween that cleanup cancels.

## Profile storage

`user://profile.json` uses schema version 4, with independently versioned progression data, competitive records by mode and duration, preferences and bounded local performance windows. Writes flush a sibling temporary file and rename it over the profile. Corrupt profiles are quarantined and newer profile schemas are read-only. [Save migration](SAVE_MIGRATION.md)

## Gesture routing and active updates

Gameplay forwards physical presses inside the arena. Releases are routed so an owned gesture can finish or cancel, including when the pointer leaves the arena. Drag movement goes to drag games and tracked touch movement goes to multitouch games. `PointerTracker` normalizes touch and desktop mouse coordinates to the challenge's local space and tracks one owner. `MultiTouchTracker` tracks distinct contacts. It requires overlapping occupancy on separate targets and releases occupancy when a contact moves off its target. The round controller drops emulated events before dispatch.

Classic sessions start with **One-handed play** enabled. Turning it off in Settings allows the selector to include Multitouch for subsequent runs. The preference is stored locally and captured at the start of each run. The same seeded selection and repetition rules apply after filtering. Desktop testers can hold A and L together. Mobile builds accept physical touch contacts only.

`RoundController` samples the monotonic active clock and calls `advance_active()` for deterministic motion and scheduled outcomes. It passes the last in-budget sample when a frame crosses the deadline, so a collision or arrival scheduled strictly before expiry still resolves in order. The deadline retains priority over input received at or after expiry. Paused and disposed rounds receive no active updates.


## Run configuration and challenge preparation

A `GameSession` snapshots duration, input capabilities and practice choice. `GameController` computes the level and seeded selection between rounds, then optionally applies one compatible modifier. A prepared scene must pass `ChallengeSolvabilityValidator` before it enters countdown. The controller tries at most three derived seeds, then the base game if modified, then the known eligible Tap Target fallback and remaining eligible base games once. A development warning identifies rejected content.

Each settlement produces one local performance sample before feedback. The analyzer tracks current-run totals and a 20-round window for each duration. Classic uses a fixed resource progression, while explicitly selected Adaptive Practice can use the duration-specific profile between rounds. Performance profiles persist on results or leaving a paused run. [Performance analytics](PERFORMANCE_ANALYTICS.md)

## Presentation

SafeScreen owns viewport and safe-area margins. The theme and design tokens provide defaults, and screen-scoped resources hold contrast and tabular typography. The HUD observes round state and elapsed time. SceneRouter owns menu, results, settings, tutorial and statistics routes. Additive schema version 2 fields persist accessibility preferences, onboarding completion, and per-duration run aggregates without changing earlier records. [Navigation](NAVIGATION.md)

## Presentation feedback

UI state and accepted partial progress feed an isolated, token-scoped coordinator. A single deferred playback slot picks the highest-priority cue, while visual effects remain scene-owned and input-transparent. The round controller still owns the deadline and scoring pipeline. [Game feel](GAME_FEEL.md)

OS-08 composes six resource-backed mode policies with the shared round engine. Session-level rules and Marathon time stay in GameController. [Session engine](SESSION_ENGINE.md)


OS-09 queues authoritative progression events outside the input callback.
Daily challenge sessions pin a deterministic schedule and use the shared round
engine. The progression service owns calendar rollover and atomic persistence
for XP, mission counters and the reward ledger. [Player progression](PLAYER_PROGRESSION.md)

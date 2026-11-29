# Architecture

## Ownership

`scenes/bootstrap.tscn` requests the main menu through `SceneRouter`. The router defers scene changes and coalesces concurrent navigation requests. It supplies game-over data directly to the incoming scene. Gameplay owns a fresh `GameController`, `GameSession`, `RoundController`, score manager, and seeded selector. Scene teardown cancels the active microgame and destroys the run.

The seven autoloads handle application lifecycle, navigation, local persistence, preferences, sound, vibration, and locale. The gameplay screen passes lifecycle events into the controller and sends score updates to persistence and haptics. The timer and scoring logic run without these services.

## Round lifecycle

```text
IDLE → PREPARING → COUNTDOWN → PLAYING → ROUND_SUCCESS → PREPARING
             │                    └──→ ROUND_FAILED → GAME_OVER
             └──→ GAME_OVER
COUNTDOWN and PLAYING can enter PAUSED and resume their suspended phase.
```

A synchronous preparation step builds and mounts the challenge. The countdown has its own monotonic deadline. At the end of the countdown, the controller flushes queued input while the round gate is closed. The play deadline starts after the microgame's synchronous `start()` returns. Input and asynchronous outcomes both check the monotonic deadline. A result at the deadline counts as a timeout. A round ID and a single settlement gate protect against repeated or stale results, and the score manager also rejects repeated round IDs.

A lost focus or app suspension pauses an active round. Countdown or time budget is frozen, and the player explicitly resumes in the foreground. The microgame subtree is disabled while paused. Existing buffered input is flushed before resuming.

## Microgame contract

Extend `BaseMiniGame` in a Control scene. Implement `configure(context)`, `prepare()`, `start()`, `submit_input(input)`, `cancel()`, and `cleanup()` as needed. Call the base implementation when overriding `start()` and `cancel()`. Preparation and start are synchronous and start must return ready for input. Process gameplay input only through `submit_input()`. Emit results via `finish(result)` or `fail(reason)` during active play. Use translation keys for failure reasons. Stop owned asynchronous work on cancellation and release resources in cleanup.

Declare the scene, unique ID, category, difficulty range, supported input type, and optional duration override in a `MiniGameDefinition`. The context provides the chosen definition, difficulty, round ID, and round seed. New gesture games should track contact starts they receive during their own active window and discard unfinished gestures across pauses. The built-in target accepts press events only.

## Profile storage

`user://profile.json` contains schema version 1, a nonnegative integral high score, and the language, sound, and vibration preferences. Writes flush a sibling temporary file and rename it over the profile in the same directory. Corrupt saves are renamed to a dated quarantine copy and defaults are restored. Individual invalid preferences fall back to defaults. Newer schemas are preserved in place and treated as read-only by this version. Gameplay and settings remain available in memory if persistence fails.

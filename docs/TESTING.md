# Testing

Run `./tests/run.sh` with Godot 4.7.2. The runner imports the project, boots the configured main scene, runs the smoke scene, then starts another process to verify the persisted score and language. Test writes use a temporary directory.

Coverage includes valid and invalid phase transitions, the precise timeout boundary, pause/resume, seeded eligibility and selection, save replacement, preference fallbacks, corrupt data recovery, future version preservation, menu and settings routes, early input, touch success, duplicate and stale outcomes, timeout, game-over payload, and restart.

Headless layout and injected events do not verify mobile safe areas or native touch dispatch. On Android and iOS, launch a signed development export, verify the layout around cutouts, tap through every screen, background during countdown and active play, resume, and relaunch after setting a new high score.

## Classic microgames

`tests/microgames.gd` exercises the original ten definitions through the production round controller with a manually advanced clock. It checks metadata, deterministic selection and generation, wrong and correct outcomes, repeated and stale signals, emulated mouse filtering, exact deadline rejection, and release of replaced scenes. Focused tests cover the four swipe directions, mouse and keyboard input, touch ownership, invalid gestures, moving target bounds and hits, timing zone reachability, and 1,000 missing-number seeds.

The layout checks mount the gameplay scene in headless viewports at the canvas sizes corresponding to 720×1280, 1080×1920, 1080×2400, 1170×2532, and 1440×3200. Each size exercises all twenty games in English and Turkish. Native device QA should also measure frame pacing around 60 FPS, verify no touch cancellation leaks across app interrupts, and check recognition and visual cue readability on real displays.


`tests/advanced_microgames.gd` tests the ten additions through the round controller and runs 1,000 seeds per procedural definition, comparing two independently prepared scenes per seed. It verifies answer uniqueness, arithmetic, object spacing, pair and arrow uniqueness, and safe lane selection. Fake clocks cover exact expiry ordering, one-time Don't Tap scoring, the extended memory countdown, and preview visibility across suspension. The suite also exercises physical touch ownership, emulated mouse rejection, multi-tap release ordering, and Escape Gap tween cancellation.

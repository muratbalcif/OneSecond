# Testing

Run `./tests/run.sh` with Godot 4.7.2. The runner imports the project, boots the configured main scene, runs the smoke scene, then starts another process to verify the persisted score and language. Test writes use a temporary directory.

Coverage includes valid and invalid phase transitions, the precise timeout boundary, pause/resume, seeded eligibility and selection, save replacement, preference fallbacks, corrupt data recovery, future version preservation, menu and settings routes, early input, touch success, duplicate and stale outcomes, timeout, game-over payload, and restart.

Headless layout and injected events do not verify mobile safe areas or native touch dispatch. On Android and iOS, launch a signed development export, verify the layout around cutouts, tap through every screen, background during countdown and active play, resume, and relaunch after setting a new high score.

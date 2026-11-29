# Audio system

The local buses are Master, Music, SFX and UI. Settings expose independent gains, sound effects, music and optional timer warning sounds. Music defaults off. Muting effects does not mute music. Zero Master disables all bus output.

Five reusable effect players prioritize important cues, replace lower-priority voices when needed and clear obsolete round tokens. A deferred single-slot coordinator coalesces simultaneous playback requests. Warning sounds are rate-limited and offered at one critical threshold for a 1-second round or at two thresholds for longer timed rounds. Untimed Zen does not schedule timer warnings.

Two reusable Music players crossfade among Main Menu, Gameplay and Game Over using original looping Ogg tracks. Gameplay pause fades out gameplay music. Explicit resume selects it again. Foreground loss clears obsolete voices and stops music.

The original, short WAV cues are `ui_click`, `round_ready`, `round_go`, `target_hit`, `partial_success`, `round_success`, `round_failure`, `round_timeout`, `time_warning`, `combo_small`, `combo_large`, `level_up`, `new_record` and `game_over`. They use softened envelopes and controlled synthesis. Regenerate the files with Python 3 and FFmpeg.

```sh
python3 tools/generate_feedback_audio.py
```

The game reads local assets during initialization. No internet service participates in playback. Check real-device playback, mixer balance, loop seams and audio focus on Android and iOS.

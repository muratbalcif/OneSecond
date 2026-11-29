# Haptic system

HapticService sends semantic cues through Godot's handheld vibration API. It uses a platform support guard and a minimum interval, with an absolute interval even for higher-priority effects. Desktop is a no-op. The adapter can be replaced by a fake support function, clock and output in tests.

| Cue | Baseline pulse |
|---|---:|
| Light | 12 ms |
| Medium | 20 ms |
| Success | 25 ms |
| Failure | 44 ms |
| Warning | 16 ms |
| Combo | 31 ms |
| Record | 38 ms |

The Android preset declares vibration permission. Haptics respect their independent preference and stop on pause, settings disable or focus loss where the platform supports cancellation. Hardware and OS vibration settings control the actual sensation. The iOS adapter uses the same Godot baseline, with no native plugin or claim of device-verified Taptic Engine behavior.

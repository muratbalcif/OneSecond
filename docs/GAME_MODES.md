# Game modes

| Mode | Active round durations | Run rules |
|---|---|---|
| Classic | 1, 2, 3, 4, 5 s | Endless, first failure ends the run. Standard competitive score thresholds. |
| Survival | 1, 2, 3, 4, 5 s | Three lives. Each failed round consumes exactly one. |
| Marathon | 1, 2, 3, 4, 5 s | A 60-second session. Misses award zero and play continues while another round fits. |
| Zen | Untimed | Practice with retry, skip and end. Optional category and fixed level. Local practice statistics only. |
| Extreme | 1 s | Starts at level 5 and progresses to 10. First failure ends the run. |
| Category Master | 1, 2, 3, 4, 5 s | One registered category. First failure ends the run. |

Each successful round awards one point. Successful deadline policies such as Don't Tap count as success. The six mode definitions are available in `data/game_modes.tres`, with individual resources under `data/modes/`.

Quick Play restores the last valid mode, duration and applicable options. The dedicated configuration screen validates eligibility before Play. Category choices come from the microgame registry and show the number of eligible games under the selected duration and input capabilities. Records are separated by mode, duration, and category where applicable. [Records](RECORD_ARCHITECTURE.md)

Zen includes static practice challenges and the intrinsic timing in Hold and Release, Dodge, Gravity Switch and Rule Switch. The untimed controller removes the ordinary round deadline. Collision, hold, and rule timing still use monotonic active time. Every game is available in Zen except the two in `ModePolicy.UNTIMED_INCOMPATIBLE` (Don't Tap and Tap If Match), which are won by letting the round timer run out. See `OS45_COMPETITIVE_COMPATIBILITY.md` for all modes.

In Classic, Survival, Extreme and Category Master a run-ending miss can be continued once for a completed rewarded ad (`revives_per_run` in `ad_config.tres`). Marathon, Zen and Daily never end on a miss; Ranked, Duels, Quick Match and AI Battle have no revive. Retry rebuilds the same seed and level with a fresh round ID.

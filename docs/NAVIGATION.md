# Navigation

The existing SceneRouter owns deferred scene changes and coalesces repeated requests.

| Screen | Actions |
|---|---|
| Launch | Show the brand during initialization. Route immediately to the menu or first-launch tutorial when ready. |
| First-launch tutorial | Three short pages for new profiles. Existing profiles go straight to the menu. Skip and Get Started persist completion and open the menu. Settings can replay it. |
| Main menu | Quick Play, Game Modes, Daily Challenge, Statistics, Settings, and the level card. The level card opens the progression dashboard. |
| Progression dashboard | View XP, the current streak, and daily mission progress. Open either challenge, missions, achievements, rewards, or the local player profile. |
| Daily challenge | Choose a duration and view the UTC date, completion reward and local best. Results offer replay with the original challenge configuration and a return to the menu. |
| Weekly challenge and missions | View the rotating objective counters and claim completed rewards. Available rewards remain listed after rollover. |
| Achievements | Filter by group, rarity, and unlock status. Select a card for its details. Back returns to the filtered list or dashboard. |
| Player profile and rewards | Edit the local display name, select an unlocked avatar, check local records, and preview milestone chest contents before claiming. |
| Gameplay | Pause, or progress through rounds to Game Over. System Back and Escape pause the run. |
| Pause | Explicitly resume, change sound or vibration, confirm Restart, or confirm Main Menu. Background return leaves the run paused. |
| Game Over | Play Again retains the run configuration. Main Menu keeps the saved duration preference. |
| Settings and Statistics | Back returns to the Main Menu. The statistics duration filter does not change the preferred duration. |

Pause and resume are round state transitions. Countdown, active time, and visual feedback continue to use the existing controller. OS Back pauses an active run. Android Back at the main menu exits the app.

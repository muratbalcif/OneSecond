# Game design

Play starts with a 600 ms readiness countdown. A localized prompt announces active play and a thin meter shows time remaining. Classic presents thirty reaction, shape, color, direction, timing, logic, memory, and attention challenges. A run uses the selected 1000, 2000, 3000, 4000, or 5000 ms active budget. Read the rule and inspect the challenge during countdown. Memory games preview the reference for at least 1100 ms before presenting the choices. [Microgame catalog](MINIGAME_CATALOG.md)

Success awards one point and shows a checkmark and success text. A wrong answer or ordinary timeout shows a cross and a localized reason, then opens the result screen after 450 ms. The player can immediately start another run. The best score is saved after each new record. Don't Tap awards a point for leaving the arena untouched until the deadline.

The seeded selector favors category variety and overdue eligible games. Classic advances through ten score-based levels. Optional Adaptive Practice uses the player’s history without changing Classic records. Difficulty controls availability, moving target speed, timing zone width, number sequence increments, memory number digits, counting range, arithmetic operators, and Arrow Hunt grid size.

Hold and Release, Drag to Target, and Dodge add single-pointer gestures. The optional Multitouch challenge requires two simultaneous touches on separate targets. Flash Target and Rule Switch reserve part of the active budget for their cue before accepting a correct selection.

The interface uses portrait layout, large type, safe-area margins, and text and symbol feedback alongside color. The palette uses `#141521`, `#202231`, `#79E8B0`, `#FF647C`, and `#79A9FF`.

At higher levels, some rounds use one compatible modifier. Streak milestones appear during success feedback and each success earns one point. [Challenge modifiers](CHALLENGE_MODIFIERS.md)

The menu exposes its duration and matching record directly above Play. Pause offers explicit resume and confirms run abandonment. Results celebrate a strict Classic record and display available local statistics. [UI and UX guidelines](UI_UX_GUIDELINES.md)

OS-07 adds lightweight hit, failure, level and streak cues. Optional music and independently adjustable effects and haptics reinforce the existing text and symbols. No cue extends or shortens the active timer.

Choose Classic, Survival, Marathon, Zen, Extreme, or Category Master. Quick Play uses the last valid configuration. [Rules and durations](GAME_MODES.md)

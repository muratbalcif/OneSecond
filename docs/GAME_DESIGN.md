# Game design

Play starts with a 600 ms readiness countdown. A localized prompt announces active play and a thin meter shows time remaining. Classic presents thirty reaction, shape, color, direction, timing, logic, memory, and attention challenges. Every round uses a 1000 ms active deadline. Read the rule and inspect the challenge during countdown. Memory games preview the reference for at least 1100 ms before presenting the choices. [Microgame catalog](MINIGAME_CATALOG.md)

Success awards one point and shows a checkmark and success text. A wrong answer or ordinary timeout shows a cross and a localized reason, then opens the result screen after 450 ms. The player can immediately start another run. The best score is saved after each new record. Don't Tap awards a point for leaving the arena untouched until the deadline.

The registry selects uniformly from eligible games after removing the previous game when alternatives are available. The default rules increase difficulty every five points up to level five. Difficulty controls availability, moving target speed, timing zone width, number sequence increments, memory number digits, counting range, arithmetic operators, and Arrow Hunt grid size.

Hold and Release, Drag to Target, and Dodge add single-pointer gestures. The optional Multitouch challenge requires two simultaneous touches on separate targets. Flash Target and Rule Switch reserve part of the active budget for their cue before accepting a correct selection.

The interface uses portrait layout, large type, safe-area margins, and text and symbol feedback alongside color. The palette uses `#141521`, `#202231`, `#79E8B0`, `#FF647C`, and `#79A9FF`.

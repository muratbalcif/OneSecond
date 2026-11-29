# Game design

Play starts with a 600 ms readiness countdown. A localized prompt announces active play and a thin meter shows time remaining. Classic presents ten reaction, shape, color, direction, timing, and logic challenges. Every round uses a 1000 ms active deadline. Read the rule and inspect the challenge during countdown. [Microgame catalog](MINIGAME_CATALOG.md)

Success awards one point and shows a checkmark and success text. A wrong answer or timeout shows a cross and a localized reason, then opens the result screen after 450 ms. The player can immediately start another run. The best score is saved after each new record.

The registry selects uniformly from eligible games after removing the previous game when alternatives are available. The default rules increase difficulty every five points up to level five. Difficulty controls availability, moving target speed, timing zone width, and number sequence increments.

The interface uses portrait layout, large type, safe-area margins, and text and symbol feedback alongside color. The palette uses `#141521`, `#202231`, `#79E8B0`, `#FF647C`, and `#79A9FF`.

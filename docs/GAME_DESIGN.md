# Game design

Play starts with a 600 ms readiness countdown. A localized prompt announces active play and a thin meter shows time remaining. The placeholder challenge asks the player to tap the center target before the default 1000 ms deadline. A click on the target or Space also works on desktop.

Success awards one point and shows a checkmark and success text. A timeout shows a cross and a localized reason, then opens the result screen after 450 ms. The player can immediately start another run. The best score is saved after each new record.

The registry selects uniformly among games eligible for the current difficulty. The default rules increase difficulty every five points up to level five. The single placeholder is eligible at every level. Difficulty and timing are resource configuration.

The interface uses portrait layout, large type, safe-area margins, and text and symbol feedback alongside color. The palette uses `#141521`, `#202231`, `#79E8B0`, `#FF647C`, and `#79A9FF`.

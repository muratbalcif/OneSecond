# UI and UX guidelines

Keep the main menu shallow. The selected duration and its Classic record sit directly above Play. The default path takes one tap and choosing another duration takes two. Statistics and Settings remain available in the top action row.

Use SafeScreen for outer margins and device insets. At the 1080-wide reference width, a 144 design-pixel control is 48 logical pixels on a 360-wide viewport. Keep primary controls at that size. Put secondary content in a vertical ScrollContainer on Settings and Statistics. Preserve the same playfield dimensions during ready, active play, feedback, and pause.

The HUD shows level and pause at the top, then score, duration and current time. The authoritative time bar changes band at half and one fifth of the selected duration. The bar length and numeric readout give the same information independently of color. Ready, Go, Pause, and result text occupy a fixed-height row. Each microgame owns its single instruction.

Use the original wordmark on the launch screen and main menu. Use the compact wordmark where vertical space is constrained. Use vector icons to reinforce localized text. Keep feedback brief and show the New Record banner only for a strict Classic improvement. Remaining visual tuning and device performance belong to physical-device QA.

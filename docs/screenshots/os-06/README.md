# OS-06 visual verification

Godot 4.7.2 Compatibility desktop captures with fixture data. English uses a 404×720 window and Turkish uses 390×844. Each sheet is arranged in this order.

1. Splash
2. Main menu and duration selector
3. Tutorial
4. Countdown
5. Gameplay
6. Pause
7. Game Over
8. New Record
9. Statistics
10. Settings

The menu, pause, and New Record also have individual captures. Reproduce from the repository root with an existing absolute output directory.

```sh
godot --path . res://tests/os06_capture.tscn -- /absolute/output/directory
```

The statistics capture uses deterministic fixture scores and category samples. Native mobile cutouts and rendering performance require physical-device QA.

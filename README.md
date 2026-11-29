# ONE SECOND

ONE SECOND is an offline portrait arcade game. Complete the active microgame within one second. Each success earns one point and starts the next round. A missed deadline ends the run.

## Run locally

1. Open `project.godot` in Godot 4.7.2 with the Compatibility renderer.
2. Run the project and choose **Play**. Wait for **Go**, then tap or click the target. On a desktop keyboard, press Space.
3. Use **Pause** or Escape to suspend play. Continue with **Resume** or Escape when the app is active. Settings can switch English and Turkish, sound, and vibration.

Run the automated checks with `./tests/run.sh`. Set `GODOT_BIN` if the editor binary has a different name.

## Mobile exports

Portrait and Compatibility are configured in the project. Android and iOS presets are included. Create the `export/` output directory, install matching Godot export templates, and configure the Android SDK/JDK or Xcode and signing in the editor. Set your release bundle identifier before distribution. The iOS preset needs an Apple team. Physical-device QA and signed builds remain pending.

- [Architecture](docs/ARCHITECTURE.md)
- [Game design](docs/GAME_DESIGN.md)
- [Roadmap](docs/ROADMAP.md)
- [Testing](docs/TESTING.md)

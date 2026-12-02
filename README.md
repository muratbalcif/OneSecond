# Reflex Rush

Reflex Rush (formerly ONE SECOND) is an offline portrait arcade game. Complete each microgame within your chosen one-to-five-second active budget. Each success earns one point and starts the next round. A wrong answer or missed deadline ends the run. Classic includes thirty microgames that unlock as the score increases.

## Run locally

1. Open `project.godot` in Godot 4.7.2 with the Compatibility renderer.
2. Run the project, select **1s–5s**, and choose **Play**. Read the challenge during the countdown. Memory rounds show the reference for at least 1.1 seconds. After **Go**, tap or swipe as instructed. On desktop, use the mouse for taps and swipes, Space for Tap Target, or the arrow keys for swipe games.
3. Use **Pause** or Escape to suspend play. Continue with **Resume** or Escape when the app is active. Settings can switch English and Turkish, sound, vibration, and One-handed play. Turn One-handed play off to enable Multitouch for subsequent runs during this app session. Desktop testers can hold A and L together for that challenge.

Run the automated checks with `./tests/run.sh`. Set `GODOT_BIN` if the editor binary has a different name.

## Mobile exports

Portrait and Compatibility are configured in the project. Android and iOS presets are included. Create the `export/` output directory, install matching Godot export templates, and configure the Android SDK/JDK or Xcode and signing in the editor. Set your release bundle identifier before distribution. The iOS preset needs an Apple team. Physical-device QA and signed builds remain pending.

- [Architecture](docs/ARCHITECTURE.md)
- [Microgame catalog](docs/MINIGAME_CATALOG.md)
- [Game design](docs/GAME_DESIGN.md)
- [Roadmap](docs/ROADMAP.md)
- [Testing](docs/TESTING.md)

- [Round duration](docs/ROUND_DURATION.md)
- [Difficulty engine](docs/DIFFICULTY_ENGINE.md)
- [Challenge modifiers](docs/CHALLENGE_MODIFIERS.md)
- [Performance analytics](docs/PERFORMANCE_ANALYTICS.md)

- [Design system](docs/DESIGN_SYSTEM.md)
- [UI and UX guidelines](docs/UI_UX_GUIDELINES.md)
- [Accessibility](docs/ACCESSIBILITY.md)
- [Navigation](docs/NAVIGATION.md)
- [OS-06 screenshots](docs/screenshots/os-06/README.md)

- [Game feel](docs/GAME_FEEL.md)
- [Audio system](docs/AUDIO_SYSTEM.md)
- [Haptic system](docs/HAPTIC_SYSTEM.md)
- [Asset licenses](docs/ASSET_LICENSES.md)

- [Game modes](docs/GAME_MODES.md)
- [Shared session engine](docs/SESSION_ENGINE.md)
- [Record architecture](docs/RECORD_ARCHITECTURE.md)

- [Player progression](docs/PLAYER_PROGRESSION.md)
- [Daily challenges](docs/DAILY_CHALLENGES.md)
- [Save migration](docs/SAVE_MIGRATION.md)
- [Mobile Firebase Core setup](docs/MOBILE_FIREBASE.md)
- [Online competition architecture](docs/ONLINE_ARCHITECTURE.md)
- [Online API](docs/API.md)
- [Deployment](docs/DEPLOYMENT.md)
- [Cosmetic architecture](docs/COSMETIC_ARCHITECTURE.md)
- [120-item cosmetic catalog](docs/COSMETIC_CATALOG.md)
- [Theme engine](docs/THEME_ENGINE.md)
- [Shape skins](docs/SHAPE_SKINS.md)
- [Second Coins economy](docs/GAME_ECONOMY.md)
- [Currency ledger](docs/CURRENCY_LEDGER.md)
- [Shop system](docs/SHOP_SYSTEM.md)
- [Cosmetic sync](docs/COSMETIC_SYNC.md)
- [OS-12 monetization architecture](docs/MONETIZATION_ARCHITECTURE.md)
- [Ad placements and frequency](docs/AD_PLACEMENTS.md) · [frequency policy](docs/AD_FREQUENCY_POLICY.md)
- [Consent and privacy](docs/CONSENT_AND_PRIVACY.md) · [purchase verification](docs/PURCHASE_VERIFICATION.md)
- [OS-13 release checklist](docs/OS13_RELEASE_CHECKLIST.md) · [security](docs/SECURITY.md) · [testing](docs/TESTING.md)
- [Monetization testing](docs/MONETIZATION_TESTING.md)

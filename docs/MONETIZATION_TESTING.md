# Monetization Testing

Run `./tests/run.sh` for Godot contract/persistence tests. Backend checks: from `backend`, run `npm run lint`, `npm run build`, `npm test`, `npm run test:e2e`, and `sh test/run-isolated.sh` (the isolated test script requires its documented PostgreSQL/Redis containers and may require Docker access).

No real ads, store purchases, consent SDK, or SSV callbacks can be tested yet because native plugins and publisher/server credentials are absent. Use platform test IDs and sandbox accounts only after native export integration. Verify airplane-mode startup, consent denied/unavailable, background during fullscreen, duplicate callbacks, purchase pending/revoked/refunded, and restore on both platforms.

Native export attempts on the current machine are blocked: Godot reports no configured Java SDK path for Android and no Godot 4.7.2 iOS export template at the expected templates directory. `xcodebuild` and Android SDK tools are present, but those missing Godot export prerequisites prevent a package build.

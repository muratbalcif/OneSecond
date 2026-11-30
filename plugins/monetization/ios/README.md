# iOS Monetization Plugin

No iOS plugin binary or `.gdip` is included. Godot's iOS plugin requires a compiled static library or XCFramework and plugin configuration; a source file alone cannot be loaded by an export. The project therefore leaves iOS ad, consent and StoreKit providers disabled.

The current machine has `xcodebuild`, but the iOS plugin cannot be verified without Godot's iOS plugin headers/project, SDK integration, a signing team, app identifiers, and AdMob/App Store server configuration. Reference SDKs: GMA 13.13.0 and StoreKit 2. Do not enable a release export until a signed iOS device build exercises purchase verification, restore, consent and interruption lifecycle.

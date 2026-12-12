# iOS Monetization Plugin

`src/one_second_ads.mm` is a GDExtension that registers the `OneSecondMonetization` singleton on iOS with the same
ad/consent methods and signals as the Android plugin (AdMob GMA 13.13.0 + UMP, child-directed, G rating).
Purchases use StoreKit 2 with the same billing methods and signals as Play Billing.

Build: download the GMA iOS SDK zip into `vendor/`, clone and build godot-cpp (see `build_plugin.sh` header), then run
`./build_plugin.sh`. Output: `addons/onesecond_ads/ios/OneSecondAds.xcframework` (committed; `vendor/` is not).

StoreKit 2 lives in `src/one_second_store.swift`; `purchase_token` is the signed transaction JWS that MZG verifies.

Push lives in `src/one_second_notifications.mm` (`OneSecondNotifications` singleton, same surface as Android). Firebase is
linked into the app by `addons/mobile_firebase`, so the bridge reaches FirebaseMessaging through the ObjC runtime only.

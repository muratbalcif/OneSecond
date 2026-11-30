# Adapter Compatibility

| Platform | SDK reference checked | Formats | Status |
|---|---|---|---|
| Android | GMA Next-Gen 1.7.0; UMP 4.0.0 | Rewarded, interstitial, banner | Not packaged; source/toolchain verification required |
| Android store | Play Billing 9.1.0 | Non-consumable, consumable, restore | Not packaged; server verification unavailable |
| iOS | GMA 13.13.0; iOS 13+ / Xcode 16+ | Rewarded, interstitial, banner | No compiled Godot plugin binary |
| iOS store | StoreKit 2 | Non-consumable, consumable, restore | Not integrated; App Store server credentials absent |
| Other networks | N/A | N/A | Not integrated; no adapter versions are claimed |

References: [GMA Android release notes](https://developers.google.com/admob/android/next-gen/rel-notes), [GMA iOS download](https://developers.google.com/admob/ios/download), [Play Billing release notes](https://developer.android.com/google/play/billing/release-notes?hl=en), [Godot iOS plugins](https://docs.godotengine.org/en/latest/tutorials/platform/ios/ios_plugin.html).

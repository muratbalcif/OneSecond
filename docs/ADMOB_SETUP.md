# AdMob Setup

AdMob is the only planned initial network. Runtime settings and resource defaults keep ads disabled and contain no real publisher or placement IDs. Never commit production identifiers or secrets in the project.

1. Create separate Android and iOS app entries in AdMob; add app IDs and format-specific test IDs via a local build configuration.
2. Integrate the platform SDK through a Godot-supported native plugin; initialize asynchronously and keep startup independent of SDK/network availability.
3. Use Google Mobile Ads Next-Gen for Android and Google Mobile Ads SDK for iOS. Set the required platform app ID in each exported application manifest/plist.
4. Use UMP to refresh consent before requesting ads. Unknown, denied, or unavailable state must block requests.
5. Use test ads and test devices through QA; production configuration remains disabled until store privacy declarations, app-ads.txt, and device validation are complete.

References: [Android quickstart](https://developers.google.com/admob/android/next-gen/quick-start), [iOS quickstart](https://developers.google.com/admob/ios/quick-start), [Android UMP](https://developers.google.com/admob/android/privacy?hl=en), [Godot Android plugins](https://docs.godotengine.org/en/stable/tutorials/platform/android/android_plugin.html).

Status: SDK/plugin integration and production IDs are not present or verified in this repository.

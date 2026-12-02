# Firebase Core for mobile

Both mobile presets use `com.mzglabs.reflexrush` (the app was renamed from ONE SECOND, `com.mzglabs.onesecond`; register the new package in Firebase). Place this app's Firebase
client configurations at `mobile/firebase/google-services.json` and
`mobile/firebase/GoogleService-Info.plist`. Keep only the matching Android
client if Firebase supplies multiple apps in one JSON file. The local files
are ignored by Git and the Godot resource importer.

Run `./tools/setup_mobile_firebase.sh` on macOS to install the Android Gradle
template and pinned iOS Firebase Core frameworks. Pass `android` or `ios`
to prepare only one platform. Android also requires the Android SDK and JDK
configured in Godot. iOS requires Xcode and an Apple team for signed device
or distribution exports.

On Android the export plugin reads the matching client, emits Firebase Android
string resources into the Gradle template and includes `firebase-common`.
The SDK's manifest provider initializes the default app from those resources.
On iOS the export plugin bundles the plist, links the four static Core
frameworks and configures the default app on the main queue after startup.

Default Firebase data collection is disabled on both platforms. This integration
adds the Firebase client foundation. Game saves and gameplay continue to run
locally. Product integrations such as authentication and cloud saves require
their own SDK and application changes.

- [Firebase Android configuration](https://firebase.google.com/docs/android/google-services-plugin-and-file)
- [Firebase Apple setup](https://firebase.google.com/docs/ios/setup)
- [Pinned iOS binary distribution](https://github.com/godot-x/firebase/releases/tag/3.1.0)

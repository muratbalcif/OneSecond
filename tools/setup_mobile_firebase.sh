#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")/.."

version=3.1.0
digest=da7273def2ff744efacaab70e2ad863d65a4225ec401f5335de40a19df8170c1
platform=${1:-all}
case "$platform" in android|ios|all) ;; *) echo "Usage: $0 [android|ios|all]" >&2; exit 2 ;; esac

if [ "$platform" != ios ] && [ ! -f android/build/build.gradle ]; then
    templates="${GODOT_TEMPLATE_DIR:-$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable}"
    test -f "$templates/android_source.zip"
    mkdir -p android/build
    unzip -q "$templates/android_source.zip" -d android/build
    cp "$templates/version.txt" android/.build_version
    touch android/build/.gdignore
fi

if [ "$platform" != android ]; then
    staging="$(mktemp -d)"
    trap 'rm -rf "$staging"' EXIT
    curl -fLsS "https://github.com/godot-x/firebase/releases/download/$version/godotx_firebase.zip" -o "$staging/sdk.zip"
    printf '%s  %s\n' "$digest" "$staging/sdk.zip" | shasum -a 256 -c -
    plugins="$staging/godotx_firebase/ios/plugins"
    mkdir -p mobile/firebase/ios-sdk
    unzip -q "$staging/sdk.zip" 'godotx_firebase/ios/plugins/*' 'godotx_firebase/LICENSE' -d "$staging"
    for framework in firebase_core/FirebaseCore firebase_core/FirebaseCoreInternal firebase_core/GoogleUtilities \
        firebase_core/FBLPromises firebase_core/FirebaseInstallations firebase_core/nanopb \
        firebase_messaging/GoogleDataTransport firebase_messaging/FirebaseMessaging \
        firebase_crashlytics/FirebaseCrashlytics firebase_crashlytics/FirebaseCoreExtension \
        firebase_crashlytics/FirebaseRemoteConfigInterop firebase_crashlytics/FirebaseSessions firebase_crashlytics/Promises; do
        ditto "$plugins/$framework.xcframework" "mobile/firebase/ios-sdk/${framework##*/}.xcframework"
    done
    cp "$staging/godotx_firebase/LICENSE" mobile/firebase/ios-sdk/LICENSE
fi

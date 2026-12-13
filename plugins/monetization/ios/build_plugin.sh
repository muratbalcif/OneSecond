#!/usr/bin/env bash
# Builds addons/onesecond_ads/ios/OneSecondAds.xcframework (GDExtension, arm64 device only).
# Needs vendor/: GoogleMobileAds.xcframework + UserMessagingPlatform.xcframework (GMA iOS SDK zip from
# dl.google.com) and godot-cpp built with: scons platform=ios arch=arm64 target=template_release
# custom_api_file=../api/extension_api.json (api from `godot --headless --dump-extension-api`).
set -euo pipefail
cd "$(dirname "$0")"
V=vendor
OUT=../../../addons/onesecond_ads/ios
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
SWIFT_LIB="$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/iphoneos"
GMA=$V/GoogleMobileAds.xcframework/ios-arm64
UMP=$V/UserMessagingPlatform.xcframework/ios-arm64
BUILD=build
FW=$BUILD/OneSecondAds.framework
rm -rf "$BUILD" && mkdir -p "$FW"

for source in one_second_ads one_second_notifications; do
xcrun --sdk iphoneos clang++ -c src/$source.mm -o $BUILD/$source.o \
	-arch arm64 -miphoneos-version-min=15.0 -isysroot "$SDK" -std=c++17 -fobjc-arc -O2 -g -fvisibility=hidden \
	-I$V/godot-cpp/include -I$V/godot-cpp/gen/include -I$V/godot-cpp/gdextension \
	-F$GMA -F$UMP
done

xcrun --sdk iphoneos swiftc -c src/one_second_store.swift -o $BUILD/one_second_store.o \
	-target arm64-apple-ios15.0 -sdk "$SDK" -O -g -parse-as-library -module-name OneSecondStore

xcrun --sdk iphoneos clang++ -dynamiclib -o $FW/OneSecondAds $BUILD/one_second_ads.o $BUILD/one_second_notifications.o $BUILD/one_second_store.o \
	-arch arm64 -miphoneos-version-min=15.0 -isysroot "$SDK" \
	-install_name @rpath/OneSecondAds.framework/OneSecondAds -ObjC \
	$V/godot-cpp/bin/libgodot-cpp.ios.template_release.arm64.a \
	-F$GMA -F$UMP -framework GoogleMobileAds -framework UserMessagingPlatform \
	-L"$SDK/usr/lib/swift" -L"$SWIFT_LIB" -Wl,-rpath,/usr/lib/swift \
	-framework UIKit -framework Foundation -framework UserNotifications -framework WebKit -framework JavaScriptCore -framework AVFoundation \
	-framework AudioToolbox -framework CoreTelephony -framework StoreKit -framework SystemConfiguration \
	-framework MessageUI -framework CoreMedia -framework MediaPlayer -framework SafariServices -framework AppTrackingTransparency \
	-lsqlite3 -lz

cat > $FW/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>OneSecondAds</string>
<key>CFBundleIdentifier</key><string>com.mzglabs.reflexrush.ads</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>15.0</string>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>
</dict></plist>
PLIST
# The SDKs are linked statically; their privacy manifests still have to ship in the app.
cp $GMA/GoogleMobileAds.framework/PrivacyInfo.xcprivacy $FW/PrivacyInfo.xcprivacy

rm -rf "$OUT/OneSecondAds.xcframework" && mkdir -p "$OUT"
# App Store Connect wants a dSYM for every framework; Xcode copies it from the xcframework into the archive.
xcrun dsymutil $FW/OneSecondAds -o $BUILD/OneSecondAds.framework.dSYM
xcrun strip -S $FW/OneSecondAds
xcodebuild -create-xcframework -framework $FW -debug-symbols "$PWD/$BUILD/OneSecondAds.framework.dSYM" -output "$OUT/OneSecondAds.xcframework" >/dev/null
echo "built $OUT/OneSecondAds.xcframework"

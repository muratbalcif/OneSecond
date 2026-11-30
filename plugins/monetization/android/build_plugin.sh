#!/usr/bin/env sh
# Builds the AdMob/UMP bridge AAR into addons/onesecond_ads/bin using the Godot Android template's Gradle wrapper.
set -eu
cd "$(dirname "$0")"
../../../android/build/gradlew -p . installPlugin --console=plain

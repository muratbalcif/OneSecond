#!/usr/bin/env sh
# Release AAB for Play Console. Requires Godot 4.7.2, Android SDK/JDK, and a release keystore.
set -eu

cd "$(dirname "$0")/.."
godot_bin="${GODOT_BIN:-godot}"
out="${1:-export/reflex-rush.aab}"
java_home="${JAVA_HOME:-/opt/homebrew/Cellar/openjdk@17/17.0.20/libexec/openjdk.jdk/Contents/Home}"
keystore="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$HOME/android-keystores/reflexrush-upload.jks}"
alias="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-reflexrush}"

if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ]; then
	if [ -f "$HOME/android-keystores/reflexrush-upload.password" ]; then
		GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat "$HOME/android-keystores/reflexrush-upload.password")"
	else
		# Falls back to .godot/export_credentials.cfg when unset.
		:
	fi
fi

mkdir -p "$(dirname "$out")"
export JAVA_HOME="$java_home"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$alias"
if [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ]; then
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
fi

echo "Exporting Android release AAB -> $out"
"$godot_bin" --headless --path . --export-release "Android" "$out"
ls -lh "$out"

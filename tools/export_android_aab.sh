#!/usr/bin/env sh
# Release AAB for Play Console. Requires Godot 4.7.2, Android SDK/JDK, and a release keystore.
# Godot preset must use gradle_build/export_format=1 (AAB) while exporting *.aab;
# this script flips the Android preset temporarily and restores APK mode afterward.
set -eu

cd "$(dirname "$0")/.."
godot_bin="${GODOT_BIN:-godot}"
out="${1:-export/reflex-rush.aab}"
presets="export_presets.cfg"
java_home="${JAVA_HOME:-/opt/homebrew/Cellar/openjdk@17/17.0.20/libexec/openjdk.jdk/Contents/Home}"
if [ ! -d "$java_home" ]; then
	java_home="$(/usr/libexec/java_home -v 17 2>/dev/null || /usr/libexec/java_home 2>/dev/null || true)"
fi
keystore="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$HOME/android-keystores/reflexrush-upload.jks}"
alias="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-reflexrush}"

case "$out" in
  *.aab) ;;
  *) echo "Output must end with .aab (got: $out)" >&2; exit 2 ;;
esac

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
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$alias"
if [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ]; then
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
fi

# Every run gets a new Play versionCode: bump version/code in the Android preset (kept after export) and
# mirror it in project.godot config/build, which About and support diagnostics show.
code="$(python3 - "$presets" project.godot <<'PY'
import pathlib, re, sys
presets, project = map(pathlib.Path, sys.argv[1:3])
text = presets.read_text()
match = re.search(r"^version/code=(\d+)$", text, re.M)
if not match:
    raise SystemExit("version/code not found in export_presets.cfg")
code = int(match.group(1)) + 1
presets.write_text(text[:match.start()] + f"version/code={code}" + text[match.end():])
conf = project.read_text()
conf, n = re.subn(r'^config/build="\d*"$', f'config/build="{code}"', conf, count=1, flags=re.M)
if n:
    project.write_text(conf)
print(code)
PY
)"
echo "versionCode -> $code"

# Backup + switch Android preset to AAB (0=APK, 1=AAB).
cp "$presets" "$presets.bak.aab-export"
restore_presets() {
	if [ -f "$presets.bak.aab-export" ]; then
		mv "$presets.bak.aab-export" "$presets"
	fi
}
trap restore_presets EXIT

python3 - "$presets" "$out" <<'PY'
import pathlib, sys
path, out = map(pathlib.Path, sys.argv[1:3])
text = path.read_text()
# Only touch the first Android preset block (preset.0).
marker = "[preset.0.options]"
idx = text.find(marker)
if idx < 0:
    raise SystemExit("Android preset.0.options not found")
end = text.find("\n[preset.", idx + 1)
block = text[idx:] if end < 0 else text[idx:end]
updated = block.replace("gradle_build/export_format=0", "gradle_build/export_format=1")
updated = updated.replace('export_path="export/reflex-rush.apk"', f'export_path="{out.as_posix()}"')
# Also handle export_path living in [preset.0] before options.
head = text[:idx]
head = head.replace('export_path="export/reflex-rush.apk"', f'export_path="{out.as_posix()}"', 1)
# The debug phone bot never ships: its export plugin cannot skip compiled scripts.
head = head.replace('exclude_filter="', 'exclude_filter="bot/*,addons/phone_bot/*,plugins/phonebot/*,', 1)
if "bot/*" not in head:
    raise SystemExit("Failed to exclude the phone bot")
if "gradle_build/export_format=1" not in updated:
    raise SystemExit("Failed to switch export_format to AAB (1)")
path.write_text(head + updated + (text[end:] if end >= 0 else ""))
print(f"preset switched to AAB -> {out}")
PY

echo "Exporting Android release AAB -> $out"
"$godot_bin" --headless --path . --export-release "Android" "$out"
test -s "$out"
ls -lh "$out"
echo "OK: upload this AAB to Play Console Internal testing"

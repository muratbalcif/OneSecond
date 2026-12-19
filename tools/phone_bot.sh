#!/bin/sh
# The phone bot: plays, records and uploads Shorts from an Android phone. See bot/phone_bot.cfg.example.
#   ./tools/phone_bot.sh build            debug APK with the bot (never for Play)
#   ./tools/phone_bot.sh install          install it, copy the settings and start
#   ./tools/phone_bot.sh stop             turn the bot off; the normal game opens again
#   ./tools/phone_bot.sh status           clips waiting on the phone and the bot's last messages
# Several devices: ANDROID_SERIAL=<serial from adb devices>. Videos per day: PER_DAY=6. PRIVACY=public|unlisted|private.
# YouTube sign-in comes from ./tools/daily_short.sh auth.
set -eu
cd "$(dirname "$0")/.."
PACKAGE=com.mzglabs.reflexrush
APK=export/reflex-rush-phonebot-debug.apk

settings() {
	python3 - "$1" "${PER_DAY:-6}" "${PRIVACY:-public}" <<'PY'
import json, sys
def read(path):
    try: return json.load(open(path))
    except FileNotFoundError: return {}
client = read("export/shorts/client_secret.json").get("installed", {})
refresh = read("export/shorts/youtube_token.json").get("refresh_token", "")
if sys.argv[1] == "true" and not refresh:
    print("No YouTube sign-in yet: clips will stay on the phone. Run ./tools/daily_short.sh auth", file=sys.stderr)
print("[bot]")
print(f"enabled={sys.argv[1]}\nper_day={int(sys.argv[2])}")
for key, value in (("privacy", sys.argv[3]), ("client_id", client.get("client_id", "")),
                   ("client_secret", client.get("client_secret", "")), ("refresh_token", refresh)):
    print(f"{key}={json.dumps(value)}")
PY
}

# Through run-as, so the sign-in never lies in a folder other apps can read.
configure() {
	settings "$1" | adb shell "run-as $PACKAGE sh -c 'mkdir -p files && cat > files/phone_bot.cfg'"
	adb shell am force-stop "$PACKAGE"
	adb shell am start -n "$(adb shell cmd package resolve-activity --brief "$PACKAGE" | tail -n 1 | tr -d '\r')"
}

case "${1:-}" in
	build)
		./plugins/phonebot/android/build_plugin.sh
		"${GODOT_BIN:-godot}" --headless --path . --export-debug Android "$APK"
		;;
	install) adb install -r "$APK"; configure true ;;
	stop) configure false ;;
	status)
		adb shell "ls -la /sdcard/Android/data/$PACKAGE/files/clips"
		adb logcat -d -s godot | grep '\[BOT\]' | tail -n 20
		;;
	*) sed -n '2,9s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac

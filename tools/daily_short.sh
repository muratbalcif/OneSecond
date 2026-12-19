#!/bin/sh
# One Reflex Rush Short: capture, encode, upload.
#   ./tools/daily_short.sh            today's short
#   ./tools/daily_short.sh auth       browser sign-in, once
#   ./tools/daily_short.sh stats      views for uploads at least 48 hours old
#   ./tools/daily_short.sh self-test
# Desktop OAuth client: export/shorts/client_secret.json (gitignored).
# First uploads stay unlisted. YOUTUBE_PRIVACY=public publishes them.
# 15 10 * * * cd /path/to/onesecond && ./tools/daily_short.sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
OUT="$ROOT/export/shorts"
GODOT=${GODOT_BIN:-godot}
STORES="https://play.google.com/store/apps/details?id=com.mzglabs.reflexrush
https://apps.apple.com/app/id6845730494"

ordinal() {
	python3 -c 'import datetime,sys; y,m,d=map(int,sys.argv[1].split("-")); print(datetime.date(y,m,d).toordinal())' "$1"
}

plan_day() {
	day=$1
	index=$(ordinal "$day")
	case $((index % 3)) in
		0) template=classic ;;
		1) template=duel ;;
		2) template=tour ;;
	esac
	if [ $((index % 2)) -eq 0 ]; then locale=tr; else locale=en; fi
	seed=$(printf '%s' "$day:$template" | shasum -a 256 | cut -c1-32)
	classic_seed=$((0x$(printf '%s' "$seed" | cut -c1-8) % 100000))
	set -- tap_target color_choice largest_shape odd_shape smallest_shape moving_target \
		find_pair arrow_hunt color_conflict flash_target biggest_number true_false \
		shadow_match stop_the_bar catch_falling dodge_obstacle
	count=$#
	start=$((index * 4 % count))
	games=""
	game_i=0
	while [ "$game_i" -lt 6 ]; do
		game_pick=$(((start + game_i) % count))
		game_n=0
		for game_name in "$@"; do
			if [ "$game_n" -eq "$game_pick" ]; then
				if [ -n "$games" ]; then games="$games,$game_name"; else games=$game_name; fi
			fi
			game_n=$((game_n + 1))
		done
		game_i=$((game_i + 1))
	done
	case "$locale:$template" in
		tr:classic) title="Tek hata, oyun biter #Shorts" ;;
		tr:duel) title="Bota karşı on tur #Shorts" ;;
		tr:tour) title="Reflex Rush'ın içine bak #Shorts" ;;
		en:classic) title="One mistake and it's over #Shorts" ;;
		en:duel) title="Ten rounds against the bot #Shorts" ;;
		en:tour) title="A look inside Reflex Rush #Shorts" ;;
	esac
	if [ "$locale" = tr ]; then
		body="Her tur bir saniye. Tek hata, oyun biter.

$STORES"
	else
		body="One second per round. One mistake ends the run.

$STORES"
	fi
}

restore_override() {
	backup=$1
	[ -f "$backup" ] || return 0
	if [ -s "$backup" ]; then
		cp "$backup" "$ROOT/override.cfg"
	else
		rm -f "$ROOT/override.cfg"
	fi
	rm -f "$backup"
}

capture() {
	mkdir -p "$folder" "$OUT/home"
	backup=$(mktemp)
	if [ -f "$ROOT/override.cfg" ]; then cp "$ROOT/override.cfg" "$backup"; else : > "$backup"; fi
	trap 'restore_override "$backup"' EXIT
	printf '%s\n' '[display]' 'window/size/window_width_override=1080' \
		'window/size/window_height_override=1920' 'window/size/always_on_top=true' > "$ROOT/override.cfg"
	events="$folder/events.json"
	if [ "$template" = classic ]; then
		HOME="$OUT/home" ONESECOND_API_BASE_URL=http://invalid.test \
			"$GODOT" --path "$ROOT" --fixed-fps 60 --write-movie "$folder/raw.avi" \
			res://tests/promo_capture.tscn -- "$events" "$locale" 1000 "$classic_seed" 12 "$games"
	else
		HOME="$OUT/home" ONESECOND_API_BASE_URL=http://invalid.test \
			"$GODOT" --path "$ROOT" --fixed-fps 60 --write-movie "$folder/raw.avi" \
			res://tests/short_capture.tscn -- "$events" "$template" "$locale" "$seed"
	fi
	restore_override "$backup"
	trap - EXIT
	[ -f "$events" ] || { echo "capture finished without an events file" >&2; exit 1; }
}

encode() {
	mp4="$folder/reflex_rush_${day}_${template}_${locale}.mp4"
	ffmpeg -v error -y -i "$folder/raw.avi" \
		-vf "scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2,format=yuv420p" \
		-map 0:v:0 -map "0:a?" -t 59 -c:v libx264 -crf 20 -preset medium -pix_fmt yuv420p \
		-c:a aac -b:a 160k -movflags +faststart "$mp4"
	rm -f "$folder/raw.avi"
}

access_token() {
	token_path="$OUT/youtube_token.json"
	[ -f "$token_path" ] || return 0
	python3 - "$token_path" "$OUT/client_secret.json" <<'PY'
import json, sys, urllib.parse, urllib.request
from datetime import datetime, timezone
token_path, secret_path = sys.argv[1:]
token = json.load(open(token_path))
expires = datetime.fromisoformat(token["expires_at"]) if token.get("expires_at") else datetime.now(timezone.utc)
if expires > datetime.now(timezone.utc) and token.get("access_token"):
    print(token["access_token"])
    raise SystemExit
secret = json.load(open(secret_path))
client = secret.get("installed") or secret.get("web")
body = urllib.parse.urlencode({"client_id": client["client_id"], "client_secret": client["client_secret"],
    "refresh_token": token["refresh_token"], "grant_type": "refresh_token"}).encode()
fresh = json.loads(urllib.request.urlopen(urllib.request.Request("https://oauth2.googleapis.com/token", data=body)).read())
fresh["refresh_token"] = token.get("refresh_token") or fresh.get("refresh_token")
from datetime import timedelta
fresh["expires_at"] = (datetime.now(timezone.utc) + timedelta(seconds=int(fresh.get("expires_in", 3600)) - 60)).isoformat()
json.dump(fresh, open(token_path, "w"), indent=2)
open(token_path, "a").write("\n")
print(fresh["access_token"])
PY
}

save_day() {
	mkdir -p "$OUT"
	python3 - "$OUT/state.json" "$day" "$template" "$locale" "$mp4" "$video_id" "$uploaded_at" <<'PY'
import json, sys
path, day, template, locale, mp4, video_id, uploaded = sys.argv[1:]
try:
    state = json.load(open(path))
except FileNotFoundError:
    state = {"days": {}}
state.setdefault("days", {})[day] = {
    "template": template, "locale": locale, "file": mp4,
    "video_id": video_id, "uploaded_at": uploaded,
}
json.dump(state, open(path, "w"), indent=2)
open(path, "a").write("\n")
PY
}

upload() {
	video_id=""
	uploaded_at=""
	token=$(access_token || true)
	if [ -z "$token" ]; then
		echo "captured $mp4"
		echo "not uploaded; add export/shorts/client_secret.json and run: ./tools/daily_short.sh auth"
		return 0
	fi
	privacy=${YOUTUBE_PRIVACY:-unlisted}
	meta="$folder/upload.json"
	TITLE="$title" BODY="$body" LOCALE="$locale" PRIVACY="$privacy" python3 -c \
		'import json,os,sys; json.dump({"snippet":{"title":os.environ["TITLE"],"description":os.environ["BODY"],"categoryId":"20","defaultLanguage":os.environ["LOCALE"]},"status":{"privacyStatus":os.environ["PRIVACY"],"selfDeclaredMadeForKids":False}}, open(sys.argv[1],"w"))' "$meta"
	headers="$folder/upload.headers"
	size=$(wc -c < "$mp4" | tr -d ' ')
	curl -sS -D "$headers" -o "$folder/upload.start" -X POST \
		-H "Authorization: Bearer $token" \
		-H "Content-Type: application/json; charset=UTF-8" \
		-H "X-Upload-Content-Type: video/mp4" \
		-H "X-Upload-Content-Length: $size" \
		--data-binary @"$meta" \
		"https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status"
	location=$(awk 'tolower($1)=="location:" {print $2}' "$headers" | tr -d '\r')
	[ -n "$location" ] || { echo "YouTube did not return an upload location" >&2; exit 1; }
	curl -sS -X PUT -H "Authorization: Bearer $token" -H "Content-Type: video/mp4" \
		--data-binary @"$mp4" "$location" > "$folder/upload.json"
	video_id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$folder/upload.json")
	uploaded_at=$(python3 -c 'from datetime import datetime,timezone; print(datetime.now(timezone.utc).isoformat())')
	echo "uploaded https://youtube.com/shorts/$video_id ($privacy)"
}

run_day() {
	plan_day "$1"
	folder="$OUT/$day"
	mkdir -p "$OUT"
	existing=$(python3 -c 'import json,sys
try: s=json.load(open(sys.argv[1]))
except FileNotFoundError: s={}
print(s.get("days",{}).get(sys.argv[2],{}).get("video_id",""))' "$OUT/state.json" "$day" 2>/dev/null || true)
	if [ -n "$existing" ] && [ "$force" -eq 0 ]; then
		echo "$day already uploaded ($existing)"
		return 0
	fi
	mp4=""
	if [ -d "$folder" ]; then
		mp4=$(find "$folder" -name 'reflex_rush_*.mp4' -print | head -n 1)
	fi
	if [ -z "$mp4" ] || [ "$force" -eq 1 ]; then
		capture
		encode
	fi
	upload
	save_day
}

auth() {
	[ -f "$OUT/client_secret.json" ] || { echo "missing $OUT/client_secret.json" >&2; exit 1; }
	python3 - "$OUT/client_secret.json" "$OUT/youtube_token.json" <<'PY'
import json, sys, urllib.parse, urllib.request, webbrowser
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
secret = json.load(open(sys.argv[1]))
client = secret.get("installed") or secret.get("web")
port, redirect = 8765, "http://127.0.0.1:8765"
scope = " ".join(["https://www.googleapis.com/auth/youtube.upload",
    "https://www.googleapis.com/auth/youtube.readonly",
    "https://www.googleapis.com/auth/yt-analytics.readonly"])
query = urllib.parse.urlencode({"client_id": client["client_id"], "redirect_uri": redirect,
    "response_type": "code", "scope": scope, "access_type": "offline", "prompt": "consent"})
url = "https://accounts.google.com/o/oauth2/v2/auth?" + query
print(url)
webbrowser.open(url)
box = {}
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        box["code"] = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("code", [""])[0]
        self.send_response(200); self.end_headers()
        self.wfile.write(b"Reflex Rush can upload. You can close this tab.")
    def log_message(self, *_args):
        return
HTTPServer(("127.0.0.1", port), Handler).handle_request()
if not box.get("code"):
    raise SystemExit("Google did not return a code")
body = urllib.parse.urlencode({"code": box["code"], "client_id": client["client_id"],
    "client_secret": client["client_secret"], "redirect_uri": redirect,
    "grant_type": "authorization_code"}).encode()
token = json.loads(urllib.request.urlopen(urllib.request.Request(
    "https://oauth2.googleapis.com/token", data=body)).read())
token["expires_at"] = (datetime.now(timezone.utc) + timedelta(seconds=int(token.get("expires_in", 3600)) - 60)).isoformat()
json.dump(token, open(sys.argv[2], "w"), indent=2)
open(sys.argv[2], "a").write("\n")
print("token saved to", sys.argv[2])
PY
}

stats() {
	token=$(access_token || true)
	[ -n "$token" ] || { echo "no token; run ./tools/daily_short.sh auth first" >&2; exit 1; }
	TOKEN="$token" python3 - "$OUT/state.json" <<'PY'
import json, os, sys, urllib.request
from datetime import datetime, timedelta, timezone
path = sys.argv[1]
state = json.load(open(path))
now = datetime.now(timezone.utc)
token = os.environ["TOKEN"]
for day, entry in state.get("days", {}).items():
    if not entry.get("video_id") or entry.get("stats"):
        continue
    uploaded = datetime.fromisoformat(entry["uploaded_at"])
    if now - uploaded < timedelta(hours=48):
        left = 48 - (now - uploaded).total_seconds() / 3600
        print(f"{entry['video_id']} waiting; {left:.1f}h left")
        continue
    req = urllib.request.Request(
        "https://www.googleapis.com/youtube/v3/videos?part=statistics&id=" + entry["video_id"],
        headers={"Authorization": "Bearer " + token})
    video = json.loads(urllib.request.urlopen(req).read())
    views = video.get("items", [{}])[0].get("statistics", {})
    entry["stats"] = {"views": int(views.get("viewCount", 0)), "likes": int(views.get("likeCount", 0)),
                       "checked_at": now.isoformat()}
    print(f"{day} {entry['template']} views={entry['stats']['views']} likes={entry['stats']['likes']}")
json.dump(state, open(path, "w"), indent=2)
open(path, "a").write("\n")
PY
}

self_test() {
	plan_day 2026-12-14
	[ "$template" = tour ]
	[ "$locale" = tr ]
	[ "$(printf '%s' "$seed" | wc -c | tr -d ' ')" -eq 32 ]
	printf '%s' "$title" | grep -q '#Shorts$'
	printf '%s' "$body" | grep -q 'play.google.com'
	printf '%s' "$body" | grep -q 'apps.apple.com'
	first=$locale
	plan_day 2026-12-15
	[ "$locale" != "$first" ]
	seen=""
	base=$(ordinal 2026-01-01)
	day_i=0
	while [ "$day_i" -lt 3 ]; do
		when=$(python3 -c 'import datetime,sys; print(datetime.date.fromordinal(int(sys.argv[1])).isoformat())' $((base + day_i)))
		plan_day "$when"
		seen="$seen $template"
		day_i=$((day_i + 1))
	done
	for name in classic duel tour; do
		printf '%s' "$seen" | grep -q "$name"
	done
	echo "daily_short self-test ok"
}

force=0
command=run
for arg in "$@"; do
	case "$arg" in
		--force) force=1 ;;
		auth|stats|self-test|cron|run) command=$arg ;;
		*) echo "commands: run, auth, stats, cron, self-test" >&2; exit 1 ;;
	esac
done

case "$command" in
	self-test) self_test ;;
	auth) auth ;;
	stats) stats ;;
	cron) echo "15 10 * * * cd $ROOT && ./tools/daily_short.sh" ;;
	run) run_day "$(date +%Y-%m-%d)" ;;
esac

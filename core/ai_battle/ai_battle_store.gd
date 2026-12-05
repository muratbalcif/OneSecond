class_name AiBattleStore
extends RefCounted

## OS-37 local AI Battle stats, kept apart from the player profile, ranked, duel and leaderboard data.
## Own file with an explicit schema version; an unknown newer version is left untouched (read-only).
## XP is deduplicated per battle id and capped per day, so a replayed result grants nothing twice.

const VERSION: int = 2
const DEFAULT_PATH: String = "user://ai_battle.json"
const MAX_SEEN: int = 64

var path: String
var data: Dictionary
var writable: bool = true


func _init(file_path: String = DEFAULT_PATH) -> void:
	path = file_path
	data = _empty()
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	var version: int = int((parsed as Dictionary).get("version", 0))
	if version > VERSION:
		writable = false
		return
	data = migrate(parsed)


static func _empty() -> Dictionary:
	return {"version": VERSION, "played": 0, "wins": 0, "losses": 0, "draws": 0, "highest_defeated": -1,
		"xp_day": "", "xp_today": 0, "xp_total": 0, "seen": [], "recent": [], "server_flag": false,
		"last_difficulty": "normal", "auto_fallback": true}


## v0 (no version key), v1 and v2 share the same fields; missing keys fall back to defaults.
## v2 turns automatic AI fallback on (disclosed by the toggle on the search screen, which still turns it off):
## v1 stored the old default (off) for everyone.
static func migrate(raw: Dictionary) -> Dictionary:
	var out: Dictionary = _empty()
	for key: String in out.keys():
		if raw.has(key) and typeof(raw[key]) == typeof(out[key]):
			out[key] = raw[key]
		elif raw.has(key) and typeof(out[key]) == TYPE_INT and raw[key] is float:
			out[key] = int(raw[key])
	if int(raw.get("version", 0)) < 2:
		out["auto_fallback"] = true
	out["version"] = VERSION
	return out


func save() -> bool:
	if not writable:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	return true


func win_rate() -> float:
	return 0.0 if int(data["played"]) == 0 else float(data["wins"]) * 100.0 / float(data["played"])


func highest_defeated() -> String:
	var index: int = int(data["highest_defeated"])
	return AiBots.DIFFICULTIES[index] if index >= 0 and index < AiBots.DIFFICULTIES.size() else ""


## Records one finished battle once. Returns the XP granted now (0 for a replay or when capped).
## `server_xp` >= 0 means the server already decided the capped XP for an online session.
func record(battle_id: String, difficulty: String, result: String, today: String, server_xp: int = -1) -> int:
	if battle_id.is_empty() or (data["seen"] as Array).has(battle_id) or result not in ["WIN", "LOSS", "DRAW"]:
		return 0
	var seen: Array = data["seen"]
	seen.append(battle_id)
	if seen.size() > MAX_SEEN:
		seen.pop_front()
	data["played"] = int(data["played"]) + 1
	match result:
		"WIN":
			data["wins"] = int(data["wins"]) + 1
			data["highest_defeated"] = maxi(int(data["highest_defeated"]), AiBots.DIFFICULTIES.find(difficulty))
		"LOSS": data["losses"] = int(data["losses"]) + 1
		"DRAW": data["draws"] = int(data["draws"]) + 1
	var recent: Array = data["recent"]
	recent.append(result)
	if recent.size() > 10:
		recent.pop_front()
	if str(data["xp_day"]) != today:
		data["xp_day"] = today
		data["xp_today"] = 0
	var room: int = maxi(0, AiBots.XP_DAILY_CAP - int(data["xp_today"]))
	var xp: int = mini(int(AiBots.XP[result]) if server_xp < 0 else server_xp, room)
	data["xp_today"] = int(data["xp_today"]) + xp
	data["xp_total"] = int(data["xp_total"]) + xp
	data["last_difficulty"] = difficulty
	save()
	return xp

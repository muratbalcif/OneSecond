class_name RotationHistory
extends RefCounted

## OS46 exposure memory for local game selection. It lives in the profile under its own key and version, so the
## profile format stays at its current version and older builds simply carry the block along untouched.
const VERSION: int = 1
const WINDOW: int = 10
const FAMILY_WINDOW: int = 24
const FINGERPRINTS: int = 200
const DAYS: int = 14

var ids: Array[StringName] = []
var mechanics: Array[StringName] = []
var families: Array[StringName] = []
var fingerprints: Array[int] = []
## Selection counter and the counter value at which each game was last selected.
var total: int = 0
var last_seen: Dictionary[StringName, int] = {}
## UTC day -> {game id: times shown}.
var days: Dictionary[String, Dictionary] = {}
var _read_only_payload: Dictionary = {}


func _init(payload: Dictionary = {}) -> void:
	var version: Variant = payload.get("schema_version", VERSION)
	if not (version is int or version is float) or version < 1:
		return
	if version > VERSION:
		# Written by a newer build: play from an empty memory and hand the block back unchanged.
		_read_only_payload = payload.duplicate(true)
		return
	ids.assign(_names(payload.get("ids"), WINDOW))
	mechanics.assign(_names(payload.get("mechanics"), WINDOW))
	families.assign(_names(payload.get("families"), FAMILY_WINDOW))
	for value: Variant in _list(payload.get("fingerprints"), FINGERPRINTS):
		if _count(value):
			fingerprints.append(int(value))
	if _count(payload.get("total")):
		total = int(payload["total"])
	var seen: Variant = payload.get("last_seen")
	if seen is Dictionary:
		for id: Variant in seen:
			if id is String and id.length() <= 40 and _count(seen[id]) and int(seen[id]) <= total:
				last_seen[StringName(id)] = int(seen[id])
	var daily: Variant = payload.get("days")
	if daily is Dictionary:
		for day: Variant in daily:
			if not day is String or not DailyChallenge.is_canonical_date(day) or not daily[day] is Dictionary:
				continue
			var counts: Dictionary = {}
			for id: Variant in daily[day]:
				if id is String and id.length() <= 40 and _count(daily[day][id]):
					counts[id] = int(daily[day][id])
			days[day] = counts
	_trim_days()


func remember(game: MiniGameDefinition, day: String) -> void:
	total += 1
	last_seen[game.id] = total
	_push(ids, game.id, WINDOW)
	_push(mechanics, game.mechanic_id(), WINDOW)
	_push(families, game.family_id(), FAMILY_WINDOW)
	if not days.has(day):
		days[day] = {}
		_trim_days()
	days[day][String(game.id)] = int(days[day].get(String(game.id), 0)) + 1


func remember_fingerprint(value: int) -> void:
	fingerprints.append(value)
	if fingerprints.size() > FINGERPRINTS:
		fingerprints.pop_front()


## Rounds since the game was last shown; a game never shown is older than everything else.
func age(id: StringName) -> int:
	return total - last_seen[id] if last_seen.has(id) else total + 1


func shown_on(day: String, id: StringName) -> int:
	return int(days.get(day, {}).get(String(id), 0))


## Newest first, for the library's "recently played" list.
func recent_games(limit: int) -> Array[StringName]:
	var games: Array[StringName] = last_seen.keys()
	games.sort_custom(func(a: StringName, b: StringName) -> bool: return last_seen[a] > last_seen[b])
	return games.slice(0, limit)


func export_data() -> Dictionary:
	if not _read_only_payload.is_empty():
		return _read_only_payload.duplicate(true)
	var seen: Dictionary = {}
	for id: StringName in last_seen:
		seen[String(id)] = last_seen[id]
	return {"schema_version": VERSION, "ids": ids.map(_text), "mechanics": mechanics.map(_text),
		"families": families.map(_text), "fingerprints": fingerprints.duplicate(), "total": total,
		"last_seen": seen, "days": days.duplicate(true)}


func _trim_days() -> void:
	var known: Array[String] = days.keys()
	known.sort()
	while known.size() > DAYS:
		days.erase(known.pop_front())


static func _push(list: Array[StringName], value: StringName, limit: int) -> void:
	list.append(value)
	if list.size() > limit:
		list.pop_front()


static func _text(value: StringName) -> String:
	return String(value)


static func _count(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= 4294967295.0


static func _list(value: Variant, limit: int) -> Array:
	return value.slice(maxi(0, value.size() - limit)) if value is Array else []


static func _names(value: Variant, limit: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for item: Variant in _list(value, limit):
		if item is String and not item.is_empty() and item.length() <= 40:
			out.append(StringName(item))
	return out

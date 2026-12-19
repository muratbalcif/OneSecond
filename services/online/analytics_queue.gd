extends RefCounted

const MAX_EVENTS: int = 300
const MAX_FILE_BYTES: int = 112 * 1024
const MAX_BATCH: int = 40
const MAX_AGE_SECONDS: int = 30 * 86400
const MAX_DURATION_MS: int = 12 * 3600 * 1000
const MODES: Array[String] = ["classic", "survival", "extreme", "zen", "focus", "marathon",
	"practice", "ranked", "daily", "weekly", "duel", "managed", "ai_battle", "quick_match"]
const FIELDS: Dictionary = {
	"session_start": ["session_id"], "session_end": ["session_id", "duration_ms"], "activity": [],
	"onboarding": ["stage"], "game_start": ["mode"], "game_end": ["mode", "outcome"],
	"minigame_selected": ["session_id", "mode", "game", "difficulty"],
	"minigame_outcome": ["mode", "game", "difficulty", "outcome"], "minigame_help": ["game", "stage"],
	"matchmaking": ["mode", "stage"], "challenge": ["mode", "stage"], "season": ["stage"],
	"economy": ["stage"], "purchase": ["stage"], "ad_reward": ["stage"], "notification": ["stage"],
}
## OS46 rotation telemetry, optional on minigame_selected.
const ROTATION_FIELDS: Array[String] = ["fingerprint", "relaxed", "rejected"]
const RELAXED: Array[String] = ["none", "small_pool", "family", "mechanic"]
const STAGES: Dictionary = {
	"onboarding": ["started", "tutorial_started", "tutorial_completed", "first_game_completed", "completed"],
	"minigame_help": ["tutorial", "hint"], "matchmaking": ["queued", "matched", "ai_fallback", "cancelled", "expired"],
	"challenge": ["viewed", "started", "completed"], "season": ["viewed", "entered", "completed"],
	"economy": ["wallet_viewed", "earn_shown", "spend_shown"], "purchase": ["offer_viewed", "checkout_started", "result_shown"],
	"ad_reward": ["offer_viewed", "requested", "result_shown"], "notification": ["opened", "destination_viewed", "action_completed"],
}
const COMMON: Array[String] = ["id", "type", "at", "platform", "locale", "app_version"]

var path: String
var consent: bool = false
var available: bool = false
var changed: bool = false
var dropped: int = 0
var owner: String = ""
var _bound: bool = false
var _platform: String
var _version: String
var _config_valid: bool
var _games: Dictionary = {}
var _events: Array[Dictionary] = []
var _session: String = ""
var _start_ms: int
var _crypto := Crypto.new()
var _uuid_pattern := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
var _date_pattern := RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d{3})?Z$")
var _version_pattern := RegEx.create_from_string("^\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}$")


func setup(file_path: String, platform: String, version: String, game_ids: Array[StringName]) -> void:
	path = file_path
	_platform = platform
	_version = version
	_config_valid = platform in ["android", "ios", "desktop"] and _version_pattern.search(version) != null
	for id: StringName in game_ids:
		_games[String(id)] = true
	_load()


func bind_owner(hash_value: String) -> void:
	if hash_value.is_empty():
		_bound = false
		return
	if owner == hash_value and _bound:
		return
	if not owner.is_empty() and owner != hash_value:
		purge(true)
	owner = hash_value
	_bound = true
	changed = consent


func set_available(value: bool) -> void:
	available = value
	if not available:
		_session = ""


func set_consent(value: bool) -> void:
	if not value:
		purge(false)
		return
	if not consent:
		consent = true
		changed = true


func collecting() -> bool:
	return _config_valid and consent and available and (owner.is_empty() or _bound)


func can_send() -> bool:
	return collecting() and _bound and not owner.is_empty()


func foreground(active: bool, now_ms: int = Time.get_ticks_msec()) -> void:
	if active and _session.is_empty() and collecting():
		_session = _uuid()
		_start_ms = now_ms
		track("session_start", {"session_id": _session})
	elif not active and not _session.is_empty():
		track("session_end", {"session_id": _session, "duration_ms": clampi(now_ms - _start_ms, 0, MAX_DURATION_MS)})
		_session = ""


func track(type: String, fields: Dictionary = {}) -> void:
	if not collecting() or not FIELDS.has(type):
		return
	var payload: Dictionary = fields.duplicate()
	if type == "minigame_selected" and not _session.is_empty():
		payload["session_id"] = _session
	if not _valid_fields(type, payload):
		return
	var id: String = _uuid()
	if id.is_empty():
		return
	var now_ms: int = floori(Time.get_unix_time_from_system() * 1000.0)
	var at: String = "%s.%03dZ" % [Time.get_datetime_string_from_unix_time(floori(now_ms / 1000.0)), now_ms % 1000]
	var event: Dictionary = {"id":id, "type":type, "at":at,
		"platform":_platform, "locale":"tr" if TranslationServer.get_locale().begins_with("tr") else "en",
		"app_version":_version}
	event.merge(payload)
	if _events.size() >= MAX_EVENTS:
		_events.pop_front()
		dropped += 1
	_events.append(event)
	changed = true


func batch(limit: int = MAX_BATCH) -> Array[Dictionary]:
	_discard_expired()
	return _events.slice(0, mini(_events.size(), limit))


func size() -> int:
	return _events.size()


func acknowledge(sent: Array[Dictionary]) -> void:
	var ids: Dictionary = {}
	for event: Dictionary in sent:
		ids[event["id"]] = true
	_events = _events.filter(func(event: Dictionary) -> bool: return not ids.has(event["id"]))
	changed = true


func purge(forget_owner: bool) -> void:
	_events.clear()
	consent = false
	changed = false
	dropped = 0
	_session = ""
	if forget_owner:
		owner = ""
		_bound = false
	if not path.is_empty():
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".tmp")


func save() -> bool:
	if not changed or not consent:
		return true
	_discard_expired()
	var serialized: String = JSON.stringify({"version":1,"owner":owner,"consent":true,"events":_events})
	if serialized.length() > MAX_FILE_BYTES:
		return false
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(serialized)
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return false
	changed = false
	return true


func _load() -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		purge(true)
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not data is Dictionary or data.get("version") != 1 or data.get("consent") != true \
			or not data.get("events") is Array or not data.get("owner") is String:
		purge(true)
		return
	var saved_owner: String = data["owner"]
	if not saved_owner.is_empty() and RegEx.create_from_string("^[0-9a-f]{64}$").search(saved_owner) == null:
		purge(true)
		return
	consent = true
	owner = saved_owner
	var seen: Dictionary = {}
	var now: int = int(Time.get_unix_time_from_system())
	for event: Variant in data["events"].slice(-MAX_EVENTS):
		if not event is Dictionary or not _valid_event(event, now) or seen.has(event["id"]):
			continue
		seen[event["id"]] = true
		for field: String in ["difficulty", "duration_ms", "reaction_ms", "fingerprint", "rejected"]:
			if event.has(field):
				event[field] = int(event[field])
		_events.append(event)
	changed = _events.size() != data["events"].size()


func _discard_expired() -> void:
	var now: int = int(Time.get_unix_time_from_system())
	var prior: int = _events.size()
	_events = _events.filter(func(event: Dictionary) -> bool: return _valid_time(event["at"], now))
	dropped += prior - _events.size()
	changed = changed or prior != _events.size()


func _valid_event(event: Dictionary, now: int) -> bool:
	if not _valid_uuid(event.get("id")) or not event.get("type") is String or not FIELDS.has(event["type"]):
		return false
	if event.get("platform") not in ["android","ios","desktop"] or event.get("locale") not in ["en","tr"] \
			or not event.get("app_version") is String or _version_pattern.search(event["app_version"]) == null \
			or not _valid_time(event.get("at"), now):
		return false
	var fields: Dictionary = event.duplicate()
	for field: String in COMMON:
		fields.erase(field)
	return _valid_fields(event["type"], fields)


func _valid_fields(type: String, fields: Dictionary) -> bool:
	var required: Array = FIELDS[type]
	for key: String in required:
		if not fields.has(key):
			return false
	for key: Variant in fields:
		if key not in required and not (key == "reaction_ms" and type == "minigame_outcome" and fields.get("outcome") == "success") \
				and not (key == "config_version" and type == "game_start") \
				and not (key in ROTATION_FIELDS and type == "minigame_selected"):
			return false
		var value: Variant = fields[key]
		match key:
			"session_id":
				if not _valid_uuid(value): return false
			"mode":
				if value not in MODES: return false
			"game":
				if not value is String or not _games.has(value): return false
			"difficulty":
				if not _integer(value, 1, 10): return false
			"duration_ms":
				if not _integer(value, 0, MAX_DURATION_MS): return false
			"reaction_ms":
				if not _integer(value, 1, 60000): return false
			"config_version", "fingerprint":
				if not _integer(value, 0, 2147483647): return false
			"rejected":
				if not _integer(value, 0, 99): return false
			"relaxed":
				if value not in RELAXED: return false
			"stage":
				if value not in STAGES.get(type, []): return false
			"outcome":
				var allowed: Array = ["completed","failed","abandoned"] if type == "game_end" else ["success","failed","timeout","abandoned"]
				if value not in allowed: return false
	return true


func _valid_uuid(value: Variant) -> bool:
	return value is String and _uuid_pattern.search(value) != null


func _valid_time(value: Variant, now: int) -> bool:
	if not value is String or _date_pattern.search(value) == null:
		return false
	var seconds: String = value.left(19)
	var timestamp: int = Time.get_unix_time_from_datetime_string(seconds)
	return timestamp >= now - MAX_AGE_SECONDS and timestamp <= now + 300 \
		and Time.get_datetime_string_from_unix_time(timestamp) == seconds


static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and value == floorf(value)


func _uuid() -> String:
	var bytes: PackedByteArray = _crypto.generate_random_bytes(16)
	if bytes.size() != 16:
		return ""
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var raw: String = bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [raw.substr(0,8),raw.substr(8,4),raw.substr(12,4),raw.substr(16,4),raw.substr(20)]

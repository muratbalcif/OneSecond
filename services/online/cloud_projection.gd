class_name OnlineCloudProjection
extends RefCounted

const FILE: String = "user://cloud-projection-v1.json"
const STATISTICS: Array[String] = [
	"total_completed_runs", "total_successful_rounds", "total_failed_rounds",
	"longest_correct_streak", "total_active_playtime_ms",
]
const PREFERENCES: Array[String] = ["language", "high_contrast", "reduced_motion", "one_handed", "round_duration_ms"]

var device_id: String
var owners: Dictionary = {}
var busy: bool


func _init() -> void:
	var file := FileAccess.open(FILE, FileAccess.READ)
	if file != null and file.get_length() < 262144:
		var decoded: Variant = JSON.parse_string(file.get_as_text())
		if decoded is Dictionary:
			device_id = str(decoded.get("device", ""))
			if decoded.get("owners") is Dictionary and decoded["owners"].size() <= 8:
				owners = decoded["owners"]
	if device_id.length() != 32 or not device_id.is_valid_hex_number():
		device_id = _new_id()


func sync(owner: String, session_valid: Callable) -> String:
	if busy:
		return "BUSY"
	if not owners.has(owner) and owners.size() >= 8:
		return "REQUEST_FAILED"
	busy = true
	var result: String = await _sync(owner, session_valid)
	busy = false
	return result


func _sync(owner: String, session_valid: Callable) -> String:
	var record: Dictionary = _record(owner)
	var pending: Variant = record.get("pending")
	if pending is Array and not pending.is_empty():
		return await _push(record, pending, session_valid)
	var result: String = await _pull(record, session_valid)
	if not result.is_empty() or not session_valid.call():
		return result if not result.is_empty() else "CANCELLED"
	var local: Dictionary = ProgressionService.progression.data.get("profile", {})
	var statistics: Dictionary = {}
	for key: String in STATISTICS:
		statistics[key] = clampi(int(local.get(key, 0)), 0, 1_000_000_000_000 if key == "total_active_playtime_ms" else 100_000_000)
	var preferences: Dictionary = {}
	for key: String in PREFERENCES:
		preferences[key] = SaveService.store.get(key)
	pending = []
	var revision: int = int(record.get("revision", 0))
	if record.get("preferences") != preferences:
		pending.append(_operation("preferences", preferences, revision))
	pending.append(_operation("local_statistics", statistics, revision))
	record["pending"] = pending
	if not _persist():
		return "REQUEST_FAILED"
	return await _push(record, pending, session_valid)


func _pull(record: Dictionary, session_valid: Callable) -> String:
	for _page: int in 16:
		var cursor: int = int(record.get("revision", 0))
		var path: String = "/sync/pull" + OnlineService.query({"deviceId": device_id, "afterRevision": cursor})
		var reply: OnlineHttp.Reply = await OnlineService.call_api(path)
		if not session_valid.call():
			return "CANCELLED"
		if not reply.ok() or not reply.data is Dictionary or not reply.data.get("operations") is Array:
			return reply.code if not reply.code.is_empty() else "INVALID_RESPONSE"
		for row: Variant in reply.data["operations"]:
			if not row is Dictionary or not row.get("operation") is Dictionary:
				return "INVALID_RESPONSE"
			var operation: Dictionary = row["operation"]
			if not operation.get("payload") is Dictionary:
				return "INVALID_RESPONSE"
			if operation.get("operationType") == "preferences":
				var projection: Dictionary = record.get("preferences", {})
				for field: String in PREFERENCES:
					if operation["payload"].has(field):
						projection[field] = operation["payload"][field]
				record["preferences"] = projection
			elif operation.get("operationType") == "local_statistics":
				var projection: Dictionary = record.get("local_statistics", {})
				for field: String in STATISTICS:
					if operation["payload"].has(field):
						projection[field] = maxi(int(projection.get(field, 0)), int(operation["payload"][field]))
				record["local_statistics"] = projection
		record["revision"] = int(reply.data.get("revision", cursor))
		if not _persist():
			return "REQUEST_FAILED"
		if not reply.data.get("hasMore", false):
			return ""
		if int(record["revision"]) <= cursor:
			return "INVALID_RESPONSE"
	return "REQUEST_FAILED"


func _push(record: Dictionary, pending: Array, session_valid: Callable) -> String:
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/sync/push", HTTPClient.METHOD_POST,
		{"deviceId": device_id, "operations": pending})
	if not session_valid.call():
		return "CANCELLED"
	if reply.code == "SYNC_REVISION_CONFLICT":
		record.erase("pending")
		_persist()
		await _pull(record, session_valid)
		return reply.code
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("receipt") is Array:
		return reply.code if not reply.code.is_empty() else "INVALID_RESPONSE"
	record.erase("pending")
	return await _pull(record, session_valid)


func apply_preferences(owner: String) -> bool:
	var record: Dictionary = owners.get(owner, {})
	var preferences: Dictionary = record.get("preferences", {})
	if preferences.is_empty():
		return false
	if preferences.get("language") in ["en", "tr"]:
		SettingsService.set_language(preferences["language"])
	if preferences.get("high_contrast") is bool:
		SettingsService.set_high_contrast(preferences["high_contrast"])
	if preferences.get("reduced_motion") is bool:
		SettingsService.set_reduced_motion(preferences["reduced_motion"])
	if preferences.get("one_handed") is bool:
		SettingsService.set_one_handed(preferences["one_handed"])
	var duration: int = int(preferences.get("round_duration_ms", 0))
	if duration in RoundDuration.VALUES:
		SettingsService.set_round_duration(duration)
	return true


func _record(owner: String) -> Dictionary:
	if not owners.get(owner) is Dictionary:
		owners[owner] = {}
	return owners[owner]


static func _operation(kind: String, payload: Dictionary, base_revision: int) -> Dictionary:
	return {"operationId": _new_id(), "operationType": kind, "schemaVersion": 1,
		"baseRevision": base_revision, "payload": payload}


static func _new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func _persist() -> bool:
	var temporary: String = FILE + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"device": device_id, "owners": owners}))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(temporary, FILE) == OK

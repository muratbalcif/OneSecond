extends Node

signal changed
signal presented(kind: StringName, amount: int)

var clock: ProgressionClock = ProgressionClock.new()
var progression: PlayerProgression
var _pending: Array[ProgressionEvent] = []
var _flush_scheduled: bool = false
var _calendar_day: String
var _calendar_elapsed: float
var _incompatible: bool


func _ready() -> void:
	var payload: Dictionary = SaveService.store.progression_payload()
	var version: Variant = payload.get("schema_version", PlayerProgression.SCHEMA_VERSION)
	_incompatible = not SaveService.store.is_writable() or ((version is int or version is float) and version > PlayerProgression.SCHEMA_VERSION)
	if payload.is_empty() and not _incompatible:
		payload = _legacy_progression()
	progression = PlayerProgression.new({} if _incompatible else payload)
	refresh()
	AppState.foreground_changed.connect(_on_foreground_changed)


func _legacy_progression() -> Dictionary:
	var records: Dictionary = {}
	var classic_best: int = 0
	for duration: int in RoundDuration.VALUES:
		var score: int = SaveService.store.best_for_duration(duration)
		records["classic:%d" % duration] = score
		classic_best = maxi(classic_best, score)
	records["classic"] = classic_best
	return {"statistics": records}


func _process(delta: float) -> void:
	_calendar_elapsed += delta
	if _calendar_elapsed >= 1.0:
		_calendar_elapsed = 0.0
		var now: int = clock.now()
		if ProgressionClock.day(now) != _calendar_day:
			refresh()


func enqueue(event: ProgressionEvent) -> void:
	if _incompatible:
		return
	_pending.append(event)
	if not _flush_scheduled:
		_flush_scheduled = true
		flush.call_deferred()


func flush() -> void:
	_flush_scheduled = false
	if _pending.is_empty():
		return
	var before: Dictionary = progression.data.duplicate(true)
	var updated: bool = false
	for event: ProgressionEvent in _pending:
		if progression.apply(event):
			updated = true
	var events: Array[ProgressionEvent] = _pending
	_pending = []
	if not updated:
		progression.data = before
		return
	if not _commit():
		progression.data = before
		_pending = events
		return
	_present_changes(before)


func refresh() -> void:
	var now: int = clock.now()
	_calendar_day = ProgressionClock.day(now)
	if _incompatible:
		return
	var before: Dictionary = progression.data.duplicate(true)
	if progression.refresh(now):
		if _commit():
			changed.emit()
		else:
			progression.data = before


func claim(id: String) -> bool:
	return claim_all([id])


func claim_all(ids: Array[String] = []) -> bool:
	if _incompatible:
		return false
	flush()
	var before: Dictionary = progression.data.duplicate(true)
	var now: int = clock.now()
	var claimed_count: int = 0
	var candidates: Array[String] = ids.duplicate()
	if candidates.is_empty():
		for id: String in progression.data["reward_ledger"]:
			candidates.append(id)
	for id: String in candidates:
		if progression.claim(id, now):
			claimed_count += 1
	if claimed_count == 0:
		return false
	if not _commit():
		progression.data = before
		return false
	_present_changes(before)
	_present(&"REWARD_CLAIMED", claimed_count)
	return true


func rename_profile(value: String) -> bool:
	return _set_identity(value, progression.data["profile"]["avatar_id"])


func select_avatar(id: String) -> bool:
	return _set_identity(progression.data["profile"]["display_name"], id)


func _set_identity(display_name: String, avatar_id: String) -> bool:
	if _incompatible:
		return false
	var before: Dictionary = progression.data.duplicate(true)
	if not progression.set_identity(display_name, avatar_id):
		return false
	if not _commit():
		progression.data = before
		return false
	changed.emit()
	return true


func _commit() -> bool:
	var error: Error = SaveService.store.commit_progression(progression.data)
	if error != OK and error != ERR_UNAVAILABLE:
		push_warning("Local progression: %s" % error_string(error))
	return error == OK


func _present_changes(before: Dictionary) -> void:
	var previous: Dictionary = before["profile"]
	var current: Dictionary = progression.data["profile"]
	var xp: int = int(current["total_xp"]) - int(previous["total_xp"])
	var achievements: int = progression.data["unlocked_achievements"].size() - before["unlocked_achievements"].size()
	if xp > 0:
		_present(&"XP_GAINED", xp)
	if achievements > 0:
		_present(&"ACHIEVEMENT_UNLOCKED", achievements)
	if int(current.get("player_level", 1)) > int(previous.get("player_level", 1)):
		_present(&"PLAYER_LEVEL_UP", int(current["player_level"]))
	if int(current["completed_daily_challenges"]) > int(previous["completed_daily_challenges"]):
		_present(&"DAILY_CHALLENGE_COMPLETE", 1)
	var weekly: int = int(current["completed_weekly_challenges"]) - int(previous["completed_weekly_challenges"])
	if weekly > 0:
		_present(&"WEEKLY_CHALLENGE_COMPLETE", weekly)
	var missions: int = 0
	for id: String in progression.data["reward_ledger"]:
		if id.begins_with("mission:") and not before["reward_ledger"].has(id):
			missions += 1
	if missions > 0:
		_present(&"MISSION_COMPLETE", missions)
	var streak: int = int(current["current_daily_streak"])
	if streak in [3, 7, 14, 30, 60, 100] and streak > int(previous["current_daily_streak"]):
		_present(&"STREAK_MILESTONE", streak)
	changed.emit()


func _present(kind: StringName, amount: int) -> void:
	FeedbackService.progression(kind, amount)
	presented.emit(kind, amount)


func _on_foreground_changed(active: bool) -> void:
	if active:
		refresh()
	else:
		flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush()

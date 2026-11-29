extends Node

var store: SaveStore = SaveStore.new("user://profile.json")
var _dirty: bool = false


func _ready() -> void:
	_report(store.load_data())
	AppState.foreground_changed.connect(_on_foreground_changed)


func record_competitive_round(configuration: RunConfigurationSnapshot, score: int) -> void:
	if configuration.record_eligible and store.record_mode(configuration.mode_id,
			configuration.duration_ms, configuration.selected_category, score, configuration.ruleset_version):
		_dirty = true


func _on_foreground_changed(active: bool) -> void:
	if not active and _dirty:
		_persist_if_needed.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_persist_if_needed()


func _persist_if_needed() -> void:
	if _dirty:
		persist()


func record_score(score: int, duration_ms: int = 1000) -> void:
	if score > store.best_for_duration(duration_ms):
		store.set_best_for_duration(duration_ms, score)
		_dirty = true
	if _dirty:
		persist()


func persist() -> void:
	var error: Error = store.persist()
	_dirty = error != OK
	_report(error)


func _report(error: Error) -> void:
	if error != OK:
		push_warning("Local profile: %s" % error_string(error))


func record_completed_run(summary: RunPerformance, duration_ms: int, practice: bool) -> void:
	# The screen persists this together with its bounded performance windows.
	store.record_run(summary, duration_ms, practice)

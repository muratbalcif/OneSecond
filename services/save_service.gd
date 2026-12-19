extends Node

var store: SaveStore = SaveStore.new("user://profile.json")
var _dirty: bool = false


func _ready() -> void:
	adopt_legacy_user_data(OS.get_user_data_dir(), "ONE SECOND")
	_report(store.load_data())
	AppState.foreground_changed.connect(_on_foreground_changed)


## Desktop user:// follows the project name, so the ONE SECOND -> Reflex Rush rename would orphan saves.
## Copies the old folder's files once, only when this install has no profile yet.
static func adopt_legacy_user_data(user_dir: String, legacy_name: String) -> int:
	if OS.has_feature("mobile") or FileAccess.file_exists(user_dir.path_join("profile.json")):
		return 0
	var legacy: String = user_dir.get_base_dir().path_join(legacy_name)
	if legacy == user_dir or not FileAccess.file_exists(legacy.path_join("profile.json")):
		return 0
	DirAccess.make_dir_recursive_absolute(user_dir)
	var copied: int = 0
	for file: String in DirAccess.get_files_at(legacy):
		if DirAccess.copy_absolute(legacy.path_join(file), user_dir.path_join(file)) == OK:
			copied += 1
	return copied


func record_competitive_round(configuration: RunConfigurationSnapshot, score: int) -> void:
	if configuration.record_eligible and store.record_mode(configuration.mode_id,
			configuration.duration_ms, configuration.selected_category, score, configuration.ruleset_version):
		_dirty = true


## Kept in memory per round and written with the next profile save or when the app leaves the foreground.
func remember_rotation(exposure: RotationHistory) -> void:
	store.set_rotation_payload(exposure.export_data())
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

extends SceneTree


func _initialize() -> void:
	var directory: String = OS.get_cmdline_user_args()[0]
	var path: String = directory.path_join("os09-test-%d.json" % Time.get_ticks_usec())
	var store := SaveStore.new(path)
	var initial := {
		"version": 3,
		"preferences": {"language": "tr", "one_handed": false, "extra": true},
		"competitive_records": {RecordKey.new(&"survival", 3000).encode(): 11},
		"extra": {"metadata": "retained"},
	}
	_write(path, initial)
	var checks: Array[bool] = []
	checks.append(store.load_data() == OK)
	checks.append(store.best_for_mode(&"survival", 3000) == 11)
	checks.append(store.language == "tr" and not store.one_handed)
	var payload: Dictionary = {"schema_version": 1, "profile": {"total_xp": 20},
		"reward_ledger": {"id": {"claimed_at": 100}}}
	checks.append(store.commit_progression(payload) == OK)
	var restored := SaveStore.new(path)
	checks.append(restored.load_data() == OK and _has_reward(restored.progression_payload()))
	var saved: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(saved) if not saved.is_empty() else null
	if not parsed is Dictionary:
		printerr("OS-09 migration profile could not be read")
		quit(1)
		return
	var on_disk: Dictionary = parsed
	checks.append(on_disk.version == SaveStore.VERSION)
	checks.append(on_disk.extra.metadata == "retained" and on_disk.preferences.extra)
	var blocked: String = path + ".tmp"
	checks.append(DirAccess.make_dir_absolute(blocked) == OK)
	checks.append(restored.commit_progression({"schema_version": 1}) != OK)
	checks.append(_has_reward(restored.progression_payload()))
	checks.append(FileAccess.get_file_as_string(path) == saved)
	DirAccess.remove_absolute(blocked)
	var future_progression: Dictionary = {"schema_version": 2, "private_extension": "untouched"}
	_write(path, {"version": SaveStore.VERSION, "progression": future_progression})
	checks.append(restored.load_data() == OK)
	checks.append(restored.commit_progression(payload) == ERR_UNAVAILABLE)
	restored.language = "tr"
	checks.append(restored.persist() == OK)
	checks.append(restored.load_data() == OK and restored.language == "tr"
		and restored.progression_payload().get("private_extension") == "untouched")
	_write(path, {"version": SaveStore.VERSION + 1, "progression": payload})
	var future: String = FileAccess.get_file_as_string(path)
	checks.append(restored.load_data() == ERR_UNAVAILABLE)
	checks.append(restored.commit_progression({"schema_version": 1}) == ERR_UNAVAILABLE)
	checks.append(restored.progression_payload().is_empty())
	checks.append(future == FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	print("OS-09 migration: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _has_reward(payload: Dictionary) -> bool:
	return payload.get("schema_version") == 1 \
		and payload.get("profile", {}).get("total_xp") == 20 \
		and payload.get("reward_ledger", {}).get("id", {}).get("claimed_at") == 100

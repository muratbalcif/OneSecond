extends SceneTree


func _initialize() -> void:
	var directory: String = OS.get_cmdline_user_args()[0]
	var path: String = directory.path_join("os11-migration-%d.json" % Time.get_ticks_usec())
	var original: Dictionary = {"version": 4, "preferences": {"language": "tr", "one_handed": false},
		"competitive_records": {RecordKey.new(&"classic", 1000).encode(): 12}, "extra": {"keep": true},
		"progression": {"schema_version": 1, "profile": {"total_xp": 250},
			"cosmetic_entitlements": {"avatar_neon": 100}}}
	_write(path, original)
	var store := SaveStore.new(path)
	var checks: Array[bool] = [store.load_data() == OK, store.language == "tr", store.best_for_duration(1000) == 12]
	var cosmetics: Dictionary = {"schema_version": 1, "inventory": {"frame_gold": {"scope": "LOCAL_ONLY"}},
		"loadout": {"theme_id": "theme_original"}, "revision": 1}
	var economy: Dictionary = {"schema_version": 1, "ledger": {"schema_version": 1, "transactions": [], "transaction_digests": {}}}
	var supports_os11: bool = store.has_method("commit_cosmetic_state")
	checks.append(supports_os11)
	if supports_os11:
		checks.append(store.call("commit_cosmetic_state", cosmetics, economy) == OK)
		var restored := SaveStore.new(path)
		checks.append(restored.load_data() == OK)
		checks.append(restored.call("cosmetic_payload").get("inventory", {}).has("frame_gold"))
		checks.append(restored.call("economy_payload").get("schema_version") == 1)
		checks.append(restored.progression_payload().get("profile", {}).get("total_xp") == 250)
		checks.append(restored.progression_payload().get("cosmetic_entitlements", {}).has("avatar_neon"))
		checks.append(restored.language == "tr" and restored.best_for_duration(1000) == 12)
		var saved := FileAccess.get_file_as_string(path)
		var data: Variant = JSON.parse_string(saved)
		checks.append(data is Dictionary and data.version == 6 and data.extra.keep)
		var future_cosmetics := cosmetics.duplicate(true)
		future_cosmetics.schema_version = 2
		checks.append(restored.call("commit_cosmetic_state", future_cosmetics, economy) == ERR_UNAVAILABLE)
		checks.append(FileAccess.get_file_as_string(path) == saved)
	DirAccess.remove_absolute(path)
	print("OS-11 migration: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)


func _write(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

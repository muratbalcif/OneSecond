extends RefCounted


func run(check: Callable, directory: String) -> void:
	var path: String = directory.path_join("os08-records.json")
	_write(path, {
		"version": 2, "external_field": {"untouched": true},
		"high_scores_by_duration": {"1000": 7, "2000": 13, "5000": 20},
		"mode_records": {
			"survival::3000": 14, "category_master:logic:3000": 22,
			"category_master:invented:2000": 99, "zen::1000": 99,
			"extreme::2000": 99,
		},
		"preferences": {"language": "tr", "music_enabled": true, "preferred_mode": "survival", "foreign": "saved"},
		"statistics": {"2000": {"runs": 2, "successes": 8}},
		"local_performance": {"2000": [{"id": "tap_target", "category": "reaction", "success": true}]},
	})
	var profile := SaveStore.new(path)
	check.call(profile.load_data() == OK and profile.best_for_duration(1000) == 7
		and profile.best_for_duration(2000) == 13 and profile.best_for_duration(5000) == 20
		and profile.best_for_mode(&"survival", 3000) == 14
		and profile.best_for_mode(&"category_master", 3000, &"logic") == 22,
		"v2 duration and existing mode records migrate into independent v3 keys")
	check.call(profile.best_for_mode(&"zen", 1000) == 0
		and profile.best_for_mode(&"extreme", 2000) == 0
		and profile.best_for_mode(&"category_master", 2000, &"invented") == 0
		and profile.best_for_mode(&"category_master", 3000, &"") == 0,
		"migration rejects noncompetitive or invalid duration and category combinations")
	var bytes: String = FileAccess.get_file_as_string(path)
	var migrated: Variant = JSON.parse_string(bytes)
	check.call(migrated is Dictionary and migrated["version"] == SaveStore.VERSION and migrated["external_field"]["untouched"]
		and migrated["preferences"]["foreign"] == "saved" and profile.language == "tr" and profile.music_enabled
		and profile.mode_statistics(&"classic", 2000)["runs"] == 2
		and profile.local_performance["2000"].size() == 1 and profile.load_data() == OK
		and FileAccess.get_file_as_string(path) == bytes, "v3 migration preserves profile history and is idempotent")

	profile.record_mode(&"category_master", 3000, &"shape", 18)
	profile.record_mode(&"category_master", 3000, &"logic", 1)
	profile.record_mode(&"extreme", 1000, &"", 4)
	profile.record_mode(&"extreme", 1000, &"", 77, 2)
	profile.set_preferred_mode_options(&"zen", &"logic", 7)
	var zen := RunConfiguration.new(1000, false, true, false, &"zen", &"logic")
	var classic := RunConfiguration.new(1000)
	for iteration: int in range(35):
		var summary := RunPerformance.new()
		summary.mode_id = &"zen"
		summary.selected_category = &"logic"
		summary.successful_rounds = 2
		summary.failed_rounds = 1
		summary.practiced_categories.append(&"logic")
		profile.record_run(summary, 1000, true)
	var samples: Array[Dictionary] = []
	for index: int in range(40):
		samples.append({"id": "quick_math", "category": "logic", "success": true,
			"active_usec": 2400000, "reaction_usec": 2200000})
	profile.set_performance_for(zen.snapshot(), {"1000": samples})
	check.call(profile.persist() == OK and profile.load_data() == OK
		and profile.best_for_mode(&"category_master", 3000, &"shape") == 18
		and profile.best_for_mode(&"category_master", 3000, &"logic") == 22
		and profile.best_for_mode(&"extreme", 1000) == 4
		and profile.preferred_mode() == &"zen" and profile.preferred_category() == &"logic"
		and profile.preferred_practice_difficulty() == 7,
		"category records, record ruleset and Quick Play options round-trip")
	var zen_stats: Dictionary = profile.mode_statistics(&"zen", 1000, &"logic", true)
	check.call(zen_stats["runs"] == 35 and zen_stats["successes"] == 70 and zen_stats["failures"] == 35
		and zen_stats["practiced_categories"]["logic"] == 35
		and profile.mode_statistics(&"classic", 1000)["runs"] == 0
		and profile.performance_for(zen.snapshot())["1000"].size() == PerformanceWindow.CAPACITY
		and profile.performance_for(zen.snapshot())["1000"][0]["reaction_usec"] == 2200000
		and not profile.performance_for(classic.snapshot()).has("1000"),
		"Zen aggregate and bounded reaction samples stay outside competitive history")


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()

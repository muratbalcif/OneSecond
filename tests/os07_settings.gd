extends RefCounted


func run(host: Node, check: Callable, directory: String) -> void:
	var previous: SaveStore = SaveService.store
	var path: String = directory.path_join("feedback-preferences.json")
	var profile := SaveStore.new(path)
	check.call(profile.load_data() == OK and not profile.music_enabled
		and profile.sound and profile.haptics and profile.time_warnings
		and profile.effect_intensity == SaveStore.EffectIntensity.STANDARD
		and is_equal_approx(profile.master_volume, SaveStore.DEFAULT_MASTER_VOLUME),
		"feedback preferences use backward-compatible defaults")

	_write(path, {
		"version": SaveStore.LEGACY_VERSION,
		"high_score": 19,
		"preferences": {"language": "tr", "sound": false, "haptics": false, "unrelated": "retained"},
	})
	check.call(profile.load_data() == OK and profile.high_score == 19
		and profile.language == "tr" and not profile.sound and not profile.haptics
		and not profile.music_enabled,
		"legacy profiles retain scores and existing preferences when audio fields are absent")

	SaveService.store = profile
	SettingsService.set_music_enabled(true)
	SettingsService.set_time_warnings(false)
	SettingsService.set_effect_intensity(SaveStore.EffectIntensity.ENHANCED)
	SettingsService.set_master_volume(0.44)
	SettingsService.set_sfx_volume(0.29)
	SettingsService.set_music_volume(0.57)
	SettingsService.set_ui_volume(0.83)
	var reopened := SaveStore.new(path)
	check.call(reopened.load_data() == OK and reopened.music_enabled and not reopened.time_warnings
		and reopened.effect_intensity == SaveStore.EffectIntensity.ENHANCED
		and is_equal_approx(reopened.master_volume, 0.44) and is_equal_approx(reopened.sfx_volume, 0.29)
		and is_equal_approx(reopened.music_volume, 0.57) and is_equal_approx(reopened.ui_volume, 0.83)
		and reopened.high_score == 19,
		"all four bus gains, music, warnings, and intensity survive profile reload")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var preferences: Dictionary = stored["preferences"]
	check.call(preferences.get("unrelated") == "retained" and stored["version"] == SaveStore.VERSION,
		"additive feedback preferences preserve profile version and unknown fields")
	preferences["master_volume"] = 18.0
	preferences["sfx_volume"] = -0.3
	preferences["music_volume"] = "invalid"
	preferences["effect_intensity"] = 1.7
	_write(path, stored)
	check.call(reopened.load_data() == OK and reopened.master_volume == 1.0 and reopened.sfx_volume == 0.0
		and is_equal_approx(reopened.music_volume, SaveStore.DEFAULT_MUSIC_VOLUME)
		and reopened.effect_intensity == SaveStore.EffectIntensity.STANDARD,
		"invalid gains and effect intensity normalize safely")

	var settings: Node = load("res://scenes/settings.tscn").instantiate()
	settings.set("page", &"game")
	host.add_child(settings)
	var sliders: Array[Node] = settings.find_children("*", "HSlider", true, false)
	check.call(sliders.size() == 4, "settings provides four functional gain controls")
	if not sliders.is_empty():
		var master: HSlider = sliders[0] as HSlider
		SaveService.persist()
		var before_drag: String = FileAccess.get_file_as_string(path)
		master.drag_started.emit()
		master.value = 0.72
		check.call(is_equal_approx(profile.master_volume, 0.72)
			and FileAccess.get_file_as_string(path) == before_drag,
			"drag previews volume immediately without writing the profile during the gesture")
		master.drag_ended.emit(true)
		check.call(reopened.load_data() == OK and is_equal_approx(reopened.master_volume, 0.72),
			"releasing the slider commits the live volume")
	settings.free()
	SaveService.store = previous
	SettingsService.changed.emit()


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

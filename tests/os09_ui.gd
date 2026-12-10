extends RefCounted

const SCENE: String = "res://scenes/progression.tscn"
const ROUTED_PAGES: Array[StringName] = [&"dashboard", &"daily", &"weekly", &"missions",
	&"achievements", &"profile", &"edit_profile", &"rewards"]


func run(runner: Node, check: Callable) -> void:
	var tree: SceneTree = runner.get_tree()
	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing := PackedStringArray()
		for index: int in range(1, 51):
			var prefix: String = "ACH_%03d" % index
			for suffix: String in ["_TITLE", "_DESC"]:
				var key: String = prefix + suffix
				if TranslationServer.translate(key) == key:
					missing.append(key)
		check.call(missing.is_empty(), "%s has all 50 achievement titles and descriptions %s" % [language, missing])
		for page: StringName in ROUTED_PAGES:
			SceneRouter.progression(page)
			await _wait_for_route(tree)
			var screen: Node = tree.current_scene
			var opened: bool = screen != null and screen.scene_file_path == SCENE and screen.get("page") == page
			check.call(opened, "%s routes to %s" % [language, page])
			if not opened:
				continue
			match page:
				&"daily":
					check.call(_find_type(screen, &"HBoxContainer", DurationSelector) != null,
						"%s daily duration selector" % language)
				&"achievements":
					check.call(_find_type(screen, &"PanelContainer", AchievementCard) != null,
						"%s achievement cards" % language)
				&"profile":
					check.call(_find_type(screen, &"LineEdit") == null and screen.find_child("QuickActions", true, false) != null,
						"%s profile shows quick actions without inline editing" % language)
				&"edit_profile":
					check.call(_find_type(screen, &"LineEdit") != null, "%s editable local name" % language)
				&"missions":
					check.call(_find_type(screen, &"ProgressBar", PremiumProgressBar) != null
						and screen.find_child("MissionObjective", true, false) is GradientCard
						and screen.find_child("MissionCompletion", true, false) is GradientCard
						and screen.find_child("MissionClaimAll", true, false) is Button,
						"%s missions use shared cards and progress while keeping reward controls" % language)
	SceneRouter.progression(&"daily")
	await _wait_for_route(tree)
	var daily: Node = tree.current_scene
	if daily != null and daily.scene_file_path == SCENE:
		var duration := _find_type(daily, &"HBoxContainer", DurationSelector) as DurationSelector
		if is_instance_valid(duration):
			duration.duration_changed.emit(3000)
		var start := daily.get("_daily_action") as Button
		if is_instance_valid(start):
			start.pressed.emit()
	await _wait_for_route(tree)
	var gameplay: Node = tree.current_scene
	var config: RunConfiguration = gameplay.get("run_configuration") if (
		gameplay != null and gameplay.scene_file_path == SceneRouter.GAMEPLAY_PATH) else null
	check.call(config != null and config.daily_challenge != null and config.duration_ms == 3000,
		"daily screen launches a pinned challenge through the shared engine")
	SceneRouter.menu()
	await _wait_for_route(tree)
	check.call(tree.current_scene != null and tree.current_scene.scene_file_path == "res://scenes/main_menu.tscn",
		"progression returns to main menu")
	TranslationServer.set_locale(locale)


func _wait_for_route(tree: SceneTree) -> void:
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame


func _find_type(node: Node, engine_type: StringName, script_type: Script = null) -> Node:
	for child: Node in node.get_children():
		if child.is_class(engine_type) and (script_type == null or child.get_script() == script_type):
			return child
		var found: Node = _find_type(child, engine_type, script_type)
		if found != null:
			return found
	return null

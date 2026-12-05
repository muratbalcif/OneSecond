extends RefCounted

const MENU: String = "res://scenes/main_menu.tscn"
const SETTINGS: String = "res://scenes/settings.tscn"
const STATISTICS: String = "res://scenes/statistics.tscn"
const TUTORIAL: String = "res://scenes/tutorial.tscn"
const GAME_OVER: String = "res://scenes/game_over.tscn"
const GAMEPLAY: String = "res://scenes/gameplay.tscn"
const MODE_SELECTION: String = "res://scenes/mode_selection.tscn"
const MODE_CONFIGURATION: String = "res://scenes/mode_configuration.tscn"
const PROGRESSION: String = "res://scenes/progression.tscn"
const SHOP: String = "res://scenes/cosmetic_shop.tscn"
const ONLINE: String = "res://scenes/online.tscn"
const SIZES: Array[Vector2i] = [
	Vector2i(360, 640), Vector2i(390, 844), Vector2i(412, 915), Vector2i(540, 960),
	Vector2i(720, 1280), Vector2i(1080, 1920), Vector2i(1080, 2400),
	Vector2i(1170, 2532), Vector2i(1440, 3200),
]


func run(runner: Node, check: Callable, directory: String) -> void:
	var previous: SaveStore = SaveService.store
	var locale: String = TranslationServer.get_locale()
	var path: String = directory.path_join("ui-profile.json")
	SaveService.store = SaveStore.new(path)
	await _routes(runner.get_tree(), check)
	_test_data(check, path)
	_test_timer(runner, check)
	await _layout(runner, check)
	runner.get_tree().unload_current_scene()
	await runner.get_tree().process_frame
	SaveService.store = previous
	TranslationServer.set_locale(locale)


func _routes(tree: SceneTree, check: Callable) -> void:
	tree.change_scene_to_file("res://scenes/bootstrap.tscn")
	if not await _wait(tree, TUTORIAL):
		check.call(false, "new profiles open optional onboarding")
		return
	check.call(true, "new profiles open optional onboarding")
	_press(tree.current_scene, "SKIP")
	if not await _wait(tree, MENU):
		check.call(false, "skip opens main menu")
		return
	check.call(SaveService.store.onboarding_complete, "skipping onboarding persists completion")
	SceneRouter.settings(&"help")
	if not await _wait(tree, SETTINGS):
		check.call(false, "settings route opens")
		return
	var tutorial_row := tree.current_scene.find_child("Row_tutorial", true, false) as Button
	if tutorial_row != null:
		tutorial_row.pressed.emit()
	if not await _wait(tree, TUTORIAL):
		check.call(false, "settings reopens tutorial")
		return
	# Replay keeps Skip; finishing without the first-run reward returns to menu.
	_press(tree.current_scene, "SKIP")
	if not await _wait(tree, MENU):
		check.call(false, "replayed tutorial can be skipped to menu")
		return
	check.call(true, "tutorial can be replayed and completed")
	SceneRouter.statistics()
	SceneRouter.settings() # A second request before the router's deferred change is ignored.
	if not await _wait(tree, STATISTICS):
		check.call(false, "statistics opens through coalesced navigator")
		return
	check.call(true, "statistics opens through coalesced navigator")
	AppState.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not await _wait(tree, MENU):
		check.call(false, "Android back leaves statistics")
		return
	SceneRouter.statistics()
	if not await _wait(tree, STATISTICS):
		check.call(false, "statistics reopens for controller navigation")
		return
	var pad_back := InputEventJoypadButton.new()
	pad_back.button_index = JOY_BUTTON_B
	pad_back.pressed = true
	tree.root.push_input(pad_back, true)
	if not await _wait(tree, MENU):
		check.call(false, "controller Back returns to menu")
		return
	check.call(true, "controller Back returns to menu")
	_press(tree.current_scene, "ACTION_PLAY")
	if not await _wait(tree, GAMEPLAY):
		check.call(false, "Play starts")
		return
	var gameplay: Node = tree.current_scene
	var controller := gameplay.get("controller") as GameController
	controller.set_process(false)
	controller._phase_timer.start(0)
	controller._process(0.0)
	AppState._last_back_ms = -AppState.BACK_DEBOUNCE_MS  # a separate press; headless frames run far under the debounce
	AppState.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var meter := gameplay.get("meter") as RoundTimeIndicator
	var frozen: float = meter.value
	await tree.process_frame
	check.call(controller.session.phase == GameState.Phase.PAUSED and meter.band == RoundTimeIndicator.Band.PAUSED
		and frozen == meter.value, "Android back pauses without changing the visual timer")
	var overlay := gameplay.get("pause_overlay") as PauseOverlay
	overlay.restart_button.pressed.emit()
	check.call(overlay.has_confirmation(), "pause restart asks for confirmation")
	overlay.cancel_button.pressed.emit()
	check.call(not overlay.has_confirmation() and controller.session.phase == GameState.Phase.PAUSED,
		"cancelling restart preserves the paused run")
	overlay.resume_button.pressed.emit()
	check.call(controller.session.phase == GameState.Phase.PAUSED and overlay.is_counting(),
		"resume counts down before the round continues")
	await overlay.resume_requested
	check.call(controller.session.phase == GameState.Phase.PLAYING, "pause overlay explicitly resumes")


func _test_data(check: Callable, path: String) -> void:
	SettingsService.set_high_contrast(true)
	SettingsService.set_reduced_motion(true)
	SettingsService.set_one_handed(false)
	var restored := SaveStore.new(path)
	check.call(restored.load_data() == OK and restored.high_contrast and restored.reduced_motion
		and not restored.one_handed and restored.onboarding_complete, "accessibility and onboarding preferences reload")
	SettingsService.set_high_contrast(false)
	SettingsService.set_reduced_motion(false)
	SettingsService.set_one_handed(true)
	var summary := RunPerformance.new()
	summary.successful_rounds = 3
	summary.highest_difficulty = 2
	summary.longest_streak = 3
	summary.reaction_count = 2
	summary.reaction_total_usec = 710000
	summary.best_reaction_usec = 300000
	SaveService.record_completed_run(summary, 3000, false)
	SaveService.persist()
	check.call(restored.load_data() == OK and restored.statistics.snapshot(3000)["successes"] == 3
		and restored.statistics.snapshot(3000)["runs"] == 1
		and restored.statistics.snapshot(1000)["runs"] == 0,
		"completed-run statistics are persisted and separated by duration")
	var result := (load(GAME_OVER) as PackedScene).instantiate() as MenuScreen
	result.run_configuration = RunConfiguration.new(3000)
	result.previous_best = 5
	result.run_score = 5
	var tied: bool = result.is_new_record()
	result.run_score = 6
	var improved: bool = result.is_new_record()
	result.run_configuration.personalized = true
	check.call(not tied and improved and not result.is_new_record(), "only strict Classic records trigger celebration")
	result.free()


func _test_timer(runner: Node, check: Callable) -> void:
	var timer := RoundTimeIndicator.new()
	runner.add_child(timer)
	var valid: bool = true
	for total: int in RoundDuration.VALUES:
		timer.display(total, total, GameState.Phase.COUNTDOWN)
		valid = valid and timer.max_value == total and timer.value == total and timer.band == RoundTimeIndicator.Band.NORMAL
		@warning_ignore("integer_division")
		var half: int = total / 2
		timer.display(total, half, GameState.Phase.PLAYING)
		valid = valid and timer.value == half and timer.band == RoundTimeIndicator.Band.WARNING
		timer.display(total, 1, GameState.Phase.PLAYING)
		valid = valid and timer.value == 1 and timer.band == RoundTimeIndicator.Band.CRITICAL
		timer.display(total, 1, GameState.Phase.PAUSED)
		valid = valid and timer.value == 1 and timer.band == RoundTimeIndicator.Band.PAUSED
		timer.display(total, -1, GameState.Phase.ROUND_SUCCESS)
		valid = valid and timer.value == 0 and timer.band == RoundTimeIndicator.Band.COMPLETED
	check.call(valid and timer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "timer bands, visual values and pointer pass-through hold across five durations")
	timer.free()


func _layout(runner: Node, check: Callable) -> void:
	var view := SubViewport.new()
	runner.add_child(view)
	for physical: Vector2i in SIZES:
		var valid: bool = true
		view.size = Vector2i(1080, roundi(1080.0 * physical.y / physical.x))
		for locale: String in ["en", "tr"]:
			TranslationServer.set_locale(locale)
			for path: String in [MENU, MODE_SELECTION, MODE_CONFIGURATION, SETTINGS, STATISTICS,
					PROGRESSION, SHOP, ONLINE, TUTORIAL, GAME_OVER]:
				var screen := (load(path) as PackedScene).instantiate() as SafeScreen
				if path == PROGRESSION:
					screen.set("page", &"profile")
				elif path == SHOP:
					screen.set("page", &"customization")
				view.add_child(screen)
				screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
				screen.size = Vector2(view.size)
				var bounds := Rect2(Vector2.ZERO, Vector2(view.size))
				# Simulated status and gesture regions exercise the native safe-rect conversion result.
				screen._apply_safe_rect(Rect2(12.0, 54.0, view.size.x - 24.0, view.size.y - 98.0), bounds)
				await runner.get_tree().process_frame
				await runner.get_tree().process_frame
				bounds = Rect2(Vector2.ZERO, screen.content.size)
				for item: Node in screen.content.get_children():
					if item is Control and item.visible:
						var rect: Rect2 = item.get_rect()
						var fits: bool = bounds.encloses(rect)
						if not fits:
							print("LAYOUT ", path, " ", locale, " ", physical, " ", item.name, " ", rect, " CONTENT ", bounds)
						valid = valid and fits
						if item is Button:
							valid = valid and item.size.y * physical.x / 1080.0 >= 47.5
				if screen._navigation != null:
					var nav_rect: Rect2 = screen._navigation.get_rect()
					var shell_bounds := Rect2(Vector2.ZERO, screen._shell.size)
					valid = valid and shell_bounds.encloses(nav_rect)
					valid = valid and nav_rect.size.y * physical.x / 1080.0 >= 47.5
				screen.queue_free()
				await runner.get_tree().process_frame
		check.call(valid, "OS-06 English and Turkish routes fit %s with simulated mobile insets" % physical)
	view.queue_free()
	await runner.get_tree().process_frame


func _press(node: Node, key: String) -> void:
	var button: Button = _find(node, key)
	if button != null:
		button.pressed.emit()


func _find(node: Node, key: String) -> Button:
	if node is Button and node.text == key:
		return node
	for child: Node in node.get_children():
		var found: Button = _find(child, key)
		if found != null:
			return found
	return null


func _wait(tree: SceneTree, path: String) -> bool:
	for iteration: int in range(30):
		if tree.current_scene != null and tree.current_scene.scene_file_path == path:
			return true
		await tree.process_frame
	return false

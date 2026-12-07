extends RefCounted

const MENU: String = "res://scenes/main_menu.tscn"
const GAMEPLAY: String = "res://scenes/gameplay.tscn"
const GAME_OVER: String = "res://scenes/game_over.tscn"


func run(runner: Node, check: Callable, directory: String) -> void:
	_test_migration(check, directory.path_join("duration-migration.json"))
	await _test_routes(runner.get_tree(), check, directory.path_join("duration-navigation.json"))


func _test_migration(check: Callable, path: String) -> void:
	var store := SaveStore.new(path)
	check.call(store.load_data() == OK and store.round_duration_ms == 1000
		and store.best_for_duration(5000) == 0, "new profile defaults to 1s and empty duration records")
	_write(path, {
		"version": 1, "high_score": 31, "future_metadata": {"keep": true},
		"preferences": {"language": "tr", "sound": false, "haptics": false, "custom": "keep"},
	})
	check.call(store.load_data() == OK and store.high_score == 31 and store.best_for_duration(1000) == 31
		and store.language == "tr" and not store.sound and not store.haptics,
		"v1 migrates the record to 1s and preserves known preferences")
	var migrated: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var preserved: bool = migrated["future_metadata"]["keep"] and migrated["preferences"]["custom"] == "keep"
	for duration_ms: int in RoundDuration.VALUES:
		if duration_ms != 1000:
			preserved = preserved and store.best_for_duration(duration_ms) == 0
	check.call(migrated["version"] == SaveStore.VERSION and migrated["high_scores_by_duration"].size() == 5
		and preserved and not migrated.has("high_score"),
		"migration writes five records and preserves unrelated profile fields")

	store.round_duration_ms = 5000
	store.set_best_for_duration(3000, 9)
	store.set_best_for_duration(5000, 7)
	store.local_performance = {"5000": [{"local_sample": true}]}
	var persisted: bool = store.persist() == OK
	var before: String = FileAccess.get_file_as_string(path)
	var restored := SaveStore.new(path)
	check.call(persisted and restored.load_data() == OK and restored.round_duration_ms == 5000
		and restored.best_for_duration(1000) == 31 and restored.best_for_duration(3000) == 9
		and restored.best_for_duration(5000) == 7 and restored.local_performance.has("5000")
		and before == FileAccess.get_file_as_string(path), "duration preference and independent local records reload without another migration")

	migrated["competitive_records"] = {
		RecordKey.new(&"classic", 1000).encode(): -2,
		RecordKey.new(&"classic", 2000).encode(): 4.5,
		RecordKey.new(&"classic", 3000).encode(): 11,
		"1:competitive:classic::6000": 99,
	}
	migrated["preferences"]["round_duration_ms"] = "3000"
	_write(path, migrated)
	check.call(restored.load_data() == OK and restored.round_duration_ms == 1000
		and restored.best_for_duration(1000) == 0 and restored.best_for_duration(2000) == 0
		and restored.best_for_duration(3000) == 11 and restored.best_for_duration(6000) == 0,
		"invalid persisted duration and records fall back independently")
	restored.persist()
	var sanitized: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check.call(not sanitized["high_scores_by_duration"].has("6000")
		and not sanitized["competitive_records"].has("1:competitive:classic::6000"),
		"unknown duration record keys are removed on write")


func _test_routes(tree: SceneTree, check: Callable, path: String) -> void:
	var previous: SaveStore = SaveService.store
	var previous_practice: bool = SettingsService.adaptive_practice
	SaveService.store = SaveStore.new(path)
	SettingsService.adaptive_practice = false
	await _visit_duration_routes(tree, check)
	await _test_practice_route(tree, check)
	tree.unload_current_scene()
	await tree.process_frame
	SaveService.store = previous
	SettingsService.adaptive_practice = previous_practice


func _visit_duration_routes(tree: SceneTree, check: Callable) -> void:
	SceneRouter.settings(&"game")
	if not await _wait_scene(tree, "res://scenes/settings.tscn"):
		check.call(false, "duration settings open")
		return
	# OS-31: Round Duration is a value row that opens a picker holding the shared DurationSelector.
	var duration_row := tree.current_scene.find_child("Row_os31_round_duration", true, false) as Button
	if duration_row != null:
		duration_row.pressed.emit()
	var selector := _selector(tree.current_scene)
	var option: Button = _button(selector, RoundDuration.label_key(4000)) if selector != null else null
	if option == null:
		check.call(false, "duration selector offers 4s")
		return
	option.pressed.emit()
	check.call(selector.selected_ms == 4000 and SaveService.store.round_duration_ms == 4000,
		"selecting the 4s button updates the persisted duration preference")
	SceneRouter.menu()
	if not await _wait_scene(tree, MENU):
		check.call(false, "duration main menu opens")
		return
	var menu_button: Button = _button(tree.current_scene, &"ACTION_PLAY")
	if menu_button == null:
		check.call(false, "main menu offers Play")
		return
	menu_button.pressed.emit()
	if not await _wait_scene(tree, GAMEPLAY):
		check.call(false, "duration gameplay route opens")
		return
	var controller := tree.current_scene.get("controller") as GameController
	controller.set_process(false)
	SettingsService.set_round_duration(2000)
	controller._phase_timer.start(0)
	controller._process(0.0)
	var meter := tree.current_scene.get("meter") as ProgressBar
	check.call(controller.configuration.duration_ms == 4000 and controller.round.timer.duration_usec() == 4000000
		and meter.max_value == 4000.0, "changing preferences cannot alter an active run or its HUD duration")
	controller.round.mini_game.finish()
	check.call(SaveService.store.best_for_duration(4000) == 1 and SaveService.store.high_score == 0,
		"successful gameplay writes only the selected duration record")
	controller._phase_timer.start(0)
	controller._process(0.0)
	controller._phase_timer.start(0)
	controller._process(0.0)
	controller.round.timer.start(0)
	controller._process(0.0)
	controller._phase_timer.start(0)
	controller._process(0.0)
	if not await _wait_scene(tree, GAME_OVER):
		check.call(false, "duration game-over route opens")
		return
	var result := tree.current_scene as MenuScreen
	check.call(result.run_configuration.duration_ms == 4000 and result.run_score == 1,
		"game over carries the selected duration and score")
	check.call(SaveService.store.local_performance.has("4000") and result.run_performance.round_count == 2
		and result.run_performance.longest_streak == 1,
		"game over persists the completed duration profile and receives run-local statistics")
	var restart: Button = _button(result, &"OS27_PLAY_AGAIN")
	if restart == null:
		check.call(false, "duration game-over scene offers Play Again")
		return
	restart.pressed.emit()
	if not await _wait_scene(tree, GAMEPLAY):
		check.call(false, "duration restart route opens")
		return
	controller = tree.current_scene.get("controller") as GameController
	check.call(controller.configuration.duration_ms == 4000 and SaveService.store.round_duration_ms == 2000,
		"Play Again retains the completed run's duration independently of the saved new-run preference")


func _test_practice_route(tree: SceneTree, check: Callable) -> void:
	SettingsService.adaptive_practice = true
	SceneRouter.play()
	if not await _wait_scene(tree, GAMEPLAY):
		check.call(false, "adaptive practice starts")
		return
	# Defer once so an already-current gameplay scene is replaced before sampling.
	await tree.process_frame
	await tree.process_frame
	var controller := tree.current_scene.get("controller") as GameController
	controller.set_process(false)
	var previous_best: int = SaveService.store.best_for_duration(controller.configuration.duration_ms)
	controller._phase_timer.start(0)
	controller._process(0.0)
	controller.round.mini_game.finish()
	check.call(controller.configuration.personalized and controller.scoring.score == 1
		and SaveService.store.best_for_duration(controller.configuration.duration_ms) == previous_best,
		"adaptive practice scores locally but does not change a Classic record")


func _selector(node: Node) -> DurationSelector:
	if node is DurationSelector:
		return node
	for child: Node in node.get_children():
		var found: DurationSelector = _selector(child)
		if found != null:
			return found
	return null


func _button(node: Node, key: StringName) -> Button:
	if node is Button and node.text == String(key):
		return node
	for child: Node in node.get_children():
		var found: Button = _button(child, key)
		if found != null:
			return found
	return null


func _wait_scene(tree: SceneTree, path: String) -> bool:
	for attempt: int in range(24):
		if tree.current_scene != null and tree.current_scene.scene_file_path == path:
			return true
		await tree.process_frame
	return false


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()

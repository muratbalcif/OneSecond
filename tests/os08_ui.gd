extends RefCounted

const MODES: String = "res://scenes/mode_selection.tscn"
const CONFIGURATION: String = "res://scenes/mode_configuration.tscn"
const GAMEPLAY: String = "res://scenes/gameplay.tscn"
const MENU: String = "res://scenes/main_menu.tscn"


func run(runner: Node, check: Callable, directory: String) -> void:
	var previous: SaveStore = SaveService.store
	var store := SaveStore.new(directory.path_join("os08-modes-ui.json"))
	store.round_duration_ms = 5000
	SaveService.store = store
	await _exercise(runner.get_tree(), check, store, directory)
	runner.get_tree().unload_current_scene()
	await runner.get_tree().process_frame
	SaveService.store = previous


func _exercise(tree: SceneTree, check: Callable, store: SaveStore, directory: String) -> void:
	var ready: bool = true
	for definition: GameModeDefinition in GameModeRegistry.new().definitions:
		SceneRouter.modes()
		if not await _wait(tree, MODES):
			ready = false
			break
		var button: Button = _button(tree.current_scene, definition.name_key)
		if button == null:
			ready = false
			break
		button.pressed.emit()
		if not await _wait(tree, CONFIGURATION):
			ready = false
			break
		var play: Button = _button(tree.current_scene, &"ACTION_PLAY")
		var uses_duration: bool = _has_duration(tree.current_scene)
		ready = ready and play != null and not play.disabled and tree.current_scene.get("mode_id") == definition.id \
			and uses_duration == (definition.id not in [&"extreme", &"zen"])
	await tree.process_frame
	check.call(ready, "all six mode cards open validated configuration with only compatible duration controls")
	if not ready:
		return

	SceneRouter.configure_mode(&"extreme")
	if not await _wait(tree, CONFIGURATION, &"extreme"):
		check.call(false, "Extreme configuration opens")
		return
	_button(tree.current_scene, &"ACTION_PLAY").pressed.emit()
	var started: bool = await _wait(tree, GAMEPLAY)
	var quick: RunConfiguration = SceneRouter.preferred_configuration()
	check.call(started and quick.mode_id == &"extreme" and quick.duration_ms == 1000
		and store.round_duration_ms == 5000, "Extreme launch fixes its duration and leaves timed preference intact")

	SceneRouter.menu()
	if not await _wait(tree, MENU):
		check.call(false, "Quick Play opens main menu")
		return
	_button(tree.current_scene, &"ACTION_PLAY").pressed.emit()
	started = await _wait(tree, GAMEPLAY)
	var active := tree.current_scene.get("controller") as GameController if started else null
	check.call(active != null and active.configuration.mode_id == &"extreme" and active.configuration.duration_ms == 1000,
		"Quick Play restores last valid mode and duration")

	var loaded := SaveStore.new(directory.path_join("os08-modes-ui.json"))
	check.call(loaded.load_data() == OK and loaded.preferred_mode() == &"extreme"
		and loaded.round_duration_ms == 5000, "validated mode preferences survive an atomic profile reload")
	await _category_route(tree, check)
	await _survival_result(tree, check)


func _survival_result(tree: SceneTree, check: Callable) -> void:
	var configuration := RunConfiguration.new(3000, false, false, false, &"survival", &"", 0, 712)
	var summary := RunPerformance.new()
	summary.mode_id = &"survival"
	summary.lives_consumed = 3
	summary.highest_difficulty = 2
	summary.successful_rounds = 8
	SceneRouter.game_over(8, &"ROUND_TIMEOUT", configuration, summary, 6)
	if not await _wait(tree, "res://scenes/game_over.tscn"):
		check.call(false, "Survival result opens")
		return
	var result := tree.current_scene as MenuScreen
	check.call(result.is_new_record() and result.run_score == 8 and _has_stat(result, tr("LIVES_CONSUMED") % 3),
		"Survival results show lives used and evaluate their own record")
	var again: Button = _button(result, &"OS27_PLAY_AGAIN")
	if again == null:
		check.call(false, "Survival result exposes Play Again")
		return
	again.pressed.emit()
	if not await _wait(tree, GAMEPLAY):
		check.call(false, "Survival restart opens gameplay")
		return
	var game := tree.current_scene.get("controller") as GameController
	var hearts := tree.current_scene.get("_hearts") as LifeIndicators
	check.call(game.configuration.mode_id == &"survival" and game.configuration.duration_ms == 3000
		and game.configuration.seed == 712 and game.lives == 3 and game.scoring.score == 0
		and hearts != null and hearts.visible,
		"Survival restart preserves the run configuration and resets its hearts and score")


func _category_route(tree: SceneTree, check: Callable) -> void:
	SceneRouter.configure_mode(&"category_master")
	if not await _wait(tree, CONFIGURATION, &"category_master"):
		check.call(false, "Category Master configuration opens")
		return
	var picker := tree.current_scene.get("_picker") as OptionButton
	var chosen: int = -1
	for index: int in range(picker.item_count):
		if picker.get_item_metadata(index) == &"shape" and not picker.is_item_disabled(index):
			chosen = index
			break
	if chosen < 0:
		check.call(false, "Category Master exposes eligible registry categories")
		return
	picker.select(chosen)
	picker.item_selected.emit(chosen)
	var play: Button = _button(tree.current_scene, &"ACTION_PLAY")
	if play == null or play.disabled:
		check.call(false, "Category Master validates a chosen category")
		return
	play.pressed.emit()
	var started: bool = await _wait(tree, GAMEPLAY)
	var controller := tree.current_scene.get("controller") as GameController if started else null
	check.call(controller != null and controller.configuration.selected_category == &"shape"
		and controller.configuration.duration_ms == 5000 and controller.round.mini_game != null
		and controller.round.mini_game.context.definition.category == &"shape",
		"Category Master starts the selected category and timed preference through the shared controller")


func _wait(tree: SceneTree, path: String, mode: StringName = &"") -> bool:
	for frame: int in range(20):
		var scene: Node = tree.current_scene
		if scene != null and scene.scene_file_path == path:
			if mode.is_empty() or scene.get("mode_id") == mode:
				return true
		await tree.process_frame
	return false


func _button(parent: Node, key: StringName) -> Button:
	if parent is Button and parent.text == String(key):
		return parent
	for child: Node in parent.get_children():
		var found: Button = _button(child, key)
		if found != null:
			return found
	return null


func _has_duration(parent: Node) -> bool:
	if parent is DurationSelector:
		return true
	for child: Node in parent.get_children():
		if _has_duration(child):
			return true
	return false


func _has_stat(node: Node, stat: String) -> bool:
	if node is Control and (node as Control).accessibility_name == stat:
		return true
	for child: Node in node.get_children():
		if _has_stat(child, stat):
			return true
	return false

extends Node

const BOOTSTRAP: String = "res://scenes/bootstrap.tscn"
const MENU: String = "res://scenes/main_menu.tscn"
const GAMEPLAY: String = "res://scenes/gameplay.tscn"
const GAME_OVER: String = "res://scenes/game_over.tscn"
const SETTINGS: String = "res://scenes/settings.tscn"

var failures: int = 0
var _clock_usec: int = 0


func _ready() -> void:
	# The runner must survive replacing the active test scene.
	_start.call_deferred()


func _start() -> void:
	var tree := get_tree()
	tree.current_scene = null
	await _run()


func check(condition: bool, description: String) -> void:
	if condition:
		print("PASS ", description)
	else:
		failures += 1
		printerr("FAIL ", description)


func _run() -> void:
	AudioService.playback_output = func(_player: AudioStreamPlayer) -> void: pass
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 2 or not arguments[1].is_absolute_path():
		printerr("Expected mode and absolute test profile directory")
		get_tree().quit(1)
		return
	var directory: String = arguments[1]
	var profile_path: String = directory.path_join("profile.json")
	if arguments[0] == "reload":
		var profile := SaveStore.new(profile_path)
		check(profile.load_data() == OK and profile.high_score == 1 and profile.language == "tr",
			"high score and language survive a second Godot process")
		var progress := PlayerProgression.new(profile.progression_payload())
		check(int(progress.data["profile"]["total_xp"]) >= 25
			and String(progress.data["profile"]["profile_id"]).length() == 36,
			"OS-09 XP and local profile survive a second Godot process")
		var duration_profile := SaveStore.new(directory.path_join("duration-navigation.json"))
		check(duration_profile.load_data() == OK and duration_profile.round_duration_ms == 2000
			and duration_profile.best_for_duration(4000) == 1 and duration_profile.high_score == 0
			and duration_profile.local_performance.has("4000"), "duration, isolated record and analytics survive process restart")
	elif arguments[0] == "feedback":
		await preload("res://tests/os07_feedback.gd").new().stress(self, check)
	elif arguments[0] == "sessions":
		var mode_rules := load("res://data/game_rules.tres") as GameRules
		await preload("res://tests/os08_modes.gd").new().stress(self, check, mode_rules.registry)
	elif arguments[0] == "ui_redesign":
		await preload("res://tests/ui_redesign.gd").new().run(self, check)
	elif arguments[0] == "os30":
		await preload("res://tests/os30_ui.gd").new().run(self, check, directory)
	elif arguments[0] == "os31":
		await preload("res://tests/os31_settings.gd").new().run(self, check, directory)
	elif arguments[0] == "os51_invites":
		await preload("res://tests/os51_invites.gd").new().run(self, check, directory)
	elif arguments[0] == "os45_support":
		await preload("res://tests/os45_support.gd").new().run(self, check, directory)
	elif arguments[0] == "os33":
		await preload("res://tests/os33_profile_customize.gd").new().run(self, check, directory)
	elif arguments[0] == "os37":
		await preload("res://tests/os37_ai_battle.gd").new().run(self, check, directory)
	elif arguments[0] == "os45_library":
		await preload("res://tests/os45_library.gd").new().run(self, check, directory)
	elif arguments[0] in ["os46_games", "os46_rotation"]:
		await load("res://tests/%s.gd" % arguments[0]).new().run(self, check, directory)
	elif arguments[0] == "os45_games":
		await preload("res://tests/os45_games.gd").new().run(self, check, directory)
	elif arguments[0] == "os45":
		await preload("res://tests/os45_difficulty.gd").new().run(self, check, directory)
	elif arguments[0] == "match_setup":
		await preload("res://tests/match_setup.gd").new().run(self, check, directory)
	elif arguments[0] == "os38":
		await preload("res://tests/os38_ai_gameplay.gd").new().run(self, check, directory)
	elif arguments[0] == "os39":
		await preload("res://tests/os39_game_modes.gd").new().run(self, check, directory)
	elif arguments[0] == "os40":
		await preload("res://tests/os40_statistics.gd").new().run(self, check, directory)
	elif arguments[0] == "os41":
		await preload("res://tests/os41_duels.gd").new().run(self, check, directory)
	elif arguments[0] == "os42":
		await preload("res://tests/os42_shop_performance.gd").new().run(self, check, directory)
	elif arguments[0] == "os43":
		await preload("res://tests/os43_results.gd").new().run(self, check, directory)
	elif arguments[0] == "os44":
		await preload("res://tests/os44_achievements.gd").new().run(self, check, directory)
	elif arguments[0] == "os45":
		await preload("res://tests/os45_onboarding.gd").new().run(self, check, directory)
	elif arguments[0] == "os46":
		await preload("res://tests/os46_auth_ui.gd").new().run(self, check, directory)
	elif arguments[0] == "os47":
		await preload("res://tests/os47_iap_availability.gd").new().run(self, check, directory)
	elif arguments[0] == "os48":
		await preload("res://tests/os48_ads_completion.gd").new().run(self, check, directory)
	elif arguments[0] in ["game_availability", "revive"]:
		await load("res://tests/%s.gd" % arguments[0]).new().run(self, check, directory)
	elif arguments[0] == "os49":
		await preload("res://tests/os49_notifications.gd").new().run(self, check, directory)
	elif arguments[0] == "os36":
		await preload("res://tests/os36_challenges.gd").new().run(self, check, directory)
	elif arguments[0] == "os35":
		await preload("res://tests/os35_home.gd").new().run(self, check, directory)
	elif arguments[0] == "os34":
		await preload("res://tests/os34_ranked_seasons.gd").new().run(self, check, directory)
	elif arguments[0] == "layout":
		await preload("res://tests/os06_ui.gd").new()._layout(self, check)
	elif arguments[0] == "os29":
		await preload("res://tests/os29_shop_preview.gd").new().run(self, check)
	elif arguments[0] == "gameplay_hud":
		await preload("res://tests/gameplay_hud.gd").new().run(self, check)
	elif arguments[0] == "matrix":
		var matrix_rules := load("res://data/game_rules.tres") as GameRules
		await preload("res://tests/os05_duration.gd").new().matrix(self, check, matrix_rules)
	else:
		check(int(ProjectSettings.get_setting("application/run/max_fps", 0)) == 60,
			"mobile frame rate is capped at the 60 FPS target")
		_test_state_machine()
		_test_timer()
		_test_os08(directory)
		var current_rules := load("res://data/game_rules.tres") as GameRules
		check(current_rules.difficulty.level_for(300) == 10, "Classic reaches level ten at 300 points")
		await preload("res://tests/os05_duration.gd").new().run(self, check, current_rules.registry)
		preload("res://tests/os05_balance.gd").new().run(check, current_rules.registry)
		preload("res://tests/os05_modifiers.gd").new().run(self, check, current_rules.registry)
		_test_round_boundary()
		_test_selection()
		var microgame_tests := preload("res://tests/microgames.gd").new(self, check)
		await microgame_tests.run()
		_test_save(directory)
		await preload("res://tests/os05_profile.gd").new().run(self, check, directory)
		preload("res://tests/os07_feedback.gd").new().run(self, check, directory)
		preload("res://tests/os07_settings.gd").new().run(self, check, directory)
		await preload("res://tests/os07_visual.gd").new().run(self, check)
		preload("res://tests/os08_modes.gd").new().run(self, check, current_rules.registry)
		preload("res://tests/os08_records.gd").new().run(check, directory)
		await preload("res://tests/os08_ui.gd").new().run(self, check, directory)
		await preload("res://tests/os09_ui.gd").new().run(self, check)
		await preload("res://tests/os06_ui.gd").new().run(self, check, directory)
		await preload("res://tests/shop_purchase.gd").new().run(self, check, directory)
		await _test_scene_flow(profile_path)
	print("SMOKE: %d failure(s)" % failures)
	get_tree().quit(1 if failures else 0)


func _test_state_machine() -> void:
	var run := GameSession.new(42)
	check(not run.advance(GameState.Phase.PLAYING) and run.round_id == 0, "reject IDLE → PLAYING")
	check(run.advance(GameState.Phase.PREPARING) and run.round_id == 1, "prepare allocates a round ID")
	check(run.advance(GameState.Phase.COUNTDOWN) and run.advance(GameState.Phase.PAUSED),
		"countdown can be suspended")
	check(not run.advance(GameState.Phase.PLAYING) and run.advance(GameState.Phase.COUNTDOWN),
		"pause resumes only its suspended phase")
	check(run.advance(GameState.Phase.PLAYING) and run.advance(GameState.Phase.ROUND_SUCCESS),
		"playing accepts a success")
	check(not run.advance(GameState.Phase.ROUND_SUCCESS) and run.advance(GameState.Phase.PREPARING)
		and run.round_id == 2, "success resolves only once and advances the round ID")


func _test_timer() -> void:
	var timer := RoundTimer.new(_now)
	timer.start()
	check(timer.remaining_ms() == 1000, "timer defaults to 1000 ms")
	_clock_usec = 999999
	check(not timer.expired(), "timer is live one microsecond before its deadline")
	_clock_usec = 1000000
	check(timer.expired() and timer.remaining_ms() == 0, "timer expires at exactly 1000 ms")
	timer.start()
	_clock_usec += 375000
	timer.pause()
	_clock_usec += 30000000
	check(not timer.expired() and timer.remaining_ms() == 625, "pause freezes the remaining budget")
	timer.resume()
	_clock_usec += 625000
	check(timer.expired(), "resume restores the remaining budget")


func _now() -> int:
	return _clock_usec


func _test_round_boundary() -> void:
	var host := Control.new()
	add_child(host)
	var config := load("res://data/game_rules.tres") as GameRules
	var definition: MiniGameDefinition = config.registry.definitions[0]
	var round := RoundController.new(RoundTimer.new(_now))
	var outcomes: Array = []
	round.resolved.connect(func(id: int, success: bool, reason: StringName) -> void:
		outcomes.append([id, success, reason]))
	check(round.prepare(MiniGameContext.new(definition, 1, 1, 11), host), "round prepares its scene")
	var previous: BaseMiniGame = round.mini_game
	round.start()
	round.dispose()
	check(round.prepare(MiniGameContext.new(definition, 2, 1, 12), host), "next round prepares its scene")
	round.start()
	previous.completed.emit({})
	round.pause()
	round.mini_game.finish()
	check(outcomes.is_empty(), "stale and paused microgame completions are ignored")
	round.resume()
	_clock_usec += 1000000
	round.mini_game.finish()
	check(outcomes == [[2, false, &"ROUND_TIMEOUT"]], "success at the deadline resolves as timeout")
	round.dispose()
	host.queue_free()


func _test_selection() -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	var registry := MiniGameRegistry.new()
	for id: StringName in [&"one", &"two", &"three"]:
		var definition := rules.registry.definitions[0].duplicate() as MiniGameDefinition
		definition.id = id
		registry.definitions.append(definition)
	var first := MiniGameSelector.new(815)
	var second := MiniGameSelector.new(815)
	var ids: Dictionary = {}
	var matches: bool = true
	for iteration: int in range(20):
		var id: StringName = first.pick(registry, 1).id
		ids[id] = true
		matches = matches and id == second.pick(registry, 1).id and first.next_seed() == second.next_seed()
	check(registry.is_valid() and matches and ids.size() > 1, "seed produces repeatable choices and round seeds")
	registry.definitions[1].minimum_difficulty = 2
	check(registry.eligible(1).size() == 2, "selection filters by difficulty")
	registry.definitions.append(registry.definitions[0])
	check(not registry.is_valid(), "registry rejects duplicate IDs")


func _test_save(directory: String) -> void:
	var path: String = directory.path_join("storage-test.json")
	var profile := SaveStore.new(path)
	check(profile.load_data() == OK and profile.high_score == 0 and profile.language == SaveStore.device_language(),
		"missing save starts with defaults")
	profile.high_score = 7
	check(SaveStore.device_language("tr") == "tr" and SaveStore.device_language("en") == "en"
		and SaveStore.device_language("de") == "en", "first launch follows the phone language, English otherwise")
	profile.language = "tr"
	profile.sound = false
	profile.haptics = false
	check(profile.persist() == OK, "write versioned save")
	profile.high_score = 8
	check(profile.persist() == OK and not FileAccess.file_exists(path + ".tmp"), "replace existing save atomically")
	var decoder := SaveStore.new(path)
	check(decoder.load_data() == OK and decoder.high_score == 8 and decoder.language == "tr"
		and not decoder.sound and not decoder.haptics, "round-trip score and settings")
	_write(path, '{"version":1,"high_score":8,"preferences":{"language":"invalid","sound":1}}')
	check(decoder.load_data() == OK and decoder.high_score == 8 and decoder.language == SaveStore.device_language()
		and decoder.sound and decoder.haptics, "invalid preferences fall back independently")
	_write(path, JSON.stringify({"version": SaveStore.VERSION + 1, "high_score": 99}))
	check(decoder.load_data() == ERR_UNAVAILABLE and decoder.persist() == ERR_UNAVAILABLE
		and FileAccess.get_file_as_string(path).contains("99"), "preserve an unknown future save version")
	_write(path, "{broken")
	check(decoder.load_data() == OK and decoder.high_score == 0 and decoder.language == SaveStore.device_language()
		and not FileAccess.file_exists(path), "invalid JSON is quarantined and defaults recover")
	var quarantined: bool = false
	for entry: String in DirAccess.get_files_at(directory):
		if entry.begins_with("storage-test.json.corrupt-"):
			quarantined = FileAccess.get_file_as_string(directory.path_join(entry)) == "{broken"
	check(quarantined and decoder.persist() == OK, "quarantine retains damaged data and allows a new save")


func _write(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(contents)
		file.close()


func _test_scene_flow(profile_path: String) -> void:
	var saves: Node = get_tree().root.get_node("SaveService")
	saves.set("store", SaveStore.new(profile_path))
	SaveService.store.onboarding_complete = true
	var app: Node = get_tree().root.get_node("AppState")
	var bootstrap := (load(BOOTSTRAP) as PackedScene).instantiate()
	add_child(bootstrap)
	check(bootstrap.is_inside_tree(), "bootstrap can be loaded")
	if not await _wait_scene(MENU):
		return
	SceneRouter.settings()
	if not await _wait_scene(SETTINGS):
		return
	var language := get_tree().current_scene.find_child("Row_os31_language", true, false) as Button
	if language != null:
		language.pressed.emit()
	var turkish := get_tree().current_scene.find_child("Option_tr", true, false) as Button
	if turkish != null:
		turkish.pressed.emit()
	check(TranslationServer.translate(&"ACTION_PLAY") == &"Oyna", "settings activate the Turkish catalog")
	SceneRouter.menu()
	if not await _wait_scene(MENU):
		return
	# This scenario exercises the real tap target. Pin the fixture instead of relying on random selection.
	var rules: GameRules = load("res://data/game_rules.tres")
	var original_registry: MiniGameRegistry = rules.registry
	var fixture_registry := MiniGameRegistry.new()
	for definition: MiniGameDefinition in original_registry.definitions:
		if definition.id == &"tap_target":
			fixture_registry.definitions.append(definition)
	rules.registry = fixture_registry
	_press("ACTION_PLAY")
	var entered: bool = await _wait_scene(GAMEPLAY)
	rules.registry = original_registry
	if not entered:
		return
	var controller := get_tree().current_scene.get("controller") as GameController
	_dispatch(_space())
	check(controller.scoring.score == 0 and controller.session.phase == GameState.Phase.COUNTDOWN,
		"countdown rejects early input")
	if not await _wait_phase(controller, GameState.Phase.PLAYING):
		return
	var original_game: BaseMiniGame = controller.round.mini_game
	var original_size: Vector2 = original_game.size
	var pause_button := get_tree().current_scene.get("pause_button") as Button
	var pause_touch := InputEventScreenTouch.new()
	pause_touch.pressed = true
	pause_touch.position = pause_button.get_global_transform_with_canvas() * (pause_button.size / 2.0)
	_dispatch(pause_touch)
	check(controller.scoring.score == 0 and controller.session.phase == GameState.Phase.PLAYING,
		"touch on the pause control stays outside gameplay")
	# Drive the actual lifecycle notifications through AppState.
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(controller.session.phase == GameState.Phase.PAUSED, "background pauses active gameplay")
	await get_tree().process_frame
	await get_tree().process_frame
	check(original_game.size == original_size, "paused navigation preserves arena geometry")
	var remaining: int = controller.round.timer.remaining_ms()
	_dispatch(_space())
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(controller.session.phase == GameState.Phase.PAUSED and controller.scoring.score == 0
		and remaining == controller.round.timer.remaining_ms(), "foreground waits for explicit resume")
	_press("GM_RESUME")  # OS-39: resume counts 3-2-1 first, the round stays paused until it ends
	await (get_tree().current_scene.get("pause_overlay") as PauseOverlay).resume_requested
	var first: BaseMiniGame = controller.round.mini_game
	var target := first.get_node_or_null("Center/Target") as Control
	check(target != null, "first scene contains the pinned tap target")
	if target == null:
		return
	var prompt: ChallengePrompt = first.find_children("*", "ChallengePrompt", true, false)[0]
	var gap: float = target.get_global_rect().position.y - prompt.get_global_rect().end.y
	check(gap >= 0.0 and gap < first.size.y * 0.16, "tap prompt stays close to the target without overlap")
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = target.get_global_transform_with_canvas() * (target.size / 2.0)
	_dispatch(event)
	check(controller.session.phase == GameState.Phase.ROUND_SUCCESS and controller.scoring.score == 1,
		"touch input completes tap_target and scores once")
	first.completed.emit({})
	first.failed.emit(&"ROUND_TIMEOUT")
	_dispatch(_space())
	check(controller.scoring.score == 1 and controller.session.phase == GameState.Phase.ROUND_SUCCESS,
		"duplicate signals and input cannot settle a finished round")
	var previous_id: int = controller.session.round_id
	if not await _wait_phase(controller, GameState.Phase.PLAYING):
		return
	controller.round.resolved.emit(previous_id, true, &"")
	check(controller.scoring.score == 1 and controller.session.phase == GameState.Phase.PLAYING,
		"stale outcome cannot settle the next round")
	if not await _wait_phase(controller, GameState.Phase.ROUND_FAILED):
		return
	check(controller.reason == &"ROUND_TIMEOUT" and controller.scoring.score == 1, "real-time timeout fails next round")
	if not await _wait_scene(GAME_OVER):
		return
	var screen := get_tree().current_scene as MenuScreen
	check(screen.run_score == 1 and screen.failure_reason == &"ROUND_TIMEOUT", "game over receives score and reason")
	check(screen.run_performance.progression_xp >= 25,
		"OS-09 real gameplay applies round and eligible completion XP to the result")
	_press("OS27_PLAY_AGAIN")
	if not await _wait_scene(GAMEPLAY):
		return
	controller = get_tree().current_scene.get("controller") as GameController
	check(controller.scoring.score == 0 and controller.session.round_id == 1,
		"restart begins a fresh run immediately")
	if not await _wait_phase(controller, GameState.Phase.PLAYING):
		return
	controller.round.timer.start(0)
	if not await _wait_scene(GAME_OVER):
		return
	_press("OS27_PLAY_AGAIN")
	if not await _wait_scene(GAMEPLAY):
		return
	check(not is_instance_valid(controller), "second restart releases the previous gameplay controller")


func _space() -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	return event


func _dispatch(event: InputEvent) -> void:
	get_tree().root.push_input(event, true)


func _press(key: String) -> void:
	var button := _find(get_tree().current_scene, "Button", key) as Button
	check(button != null and not button.disabled, "screen exposes " + key)
	if button != null:
		button.pressed.emit()


func _find(parent: Node, type_name: String, key: String = "") -> Node:
	if parent.is_class(type_name) and (key.is_empty() or parent.get("text") == key):
		return parent
	for child: Node in parent.get_children():
		var result: Node = _find(child, type_name, key)
		if result != null:
			return result
	return null


func _wait_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < deadline:
		if get_tree().current_scene != null and get_tree().current_scene.scene_file_path == path:
			check(true, "navigated to " + path)
			return true
		await get_tree().process_frame
	check(false, "navigated to " + path)
	return false


func _wait_phase(controller: GameController, phase: GameState.Phase) -> bool:
	var deadline: int = Time.get_ticks_msec() + 3500
	while is_instance_valid(controller) and Time.get_ticks_msec() < deadline:
		if controller.session.phase == phase:
			return true
		await get_tree().process_frame
	check(false, "entered phase " + GameState.Phase.keys()[phase])
	return false


func _test_os08(directory: String) -> void:
	var timer := RoundTimer.new(_now)
	timer.start_untimed()
	_clock_usec += 10000000
	check(not timer.expired() and timer.elapsed_usec() == 10000000, "Zen has no ordinary deadline")
	timer.pause()
	_clock_usec += 5000000
	check(timer.elapsed_usec() == 10000000, "Zen pause freezes elapsed time")
	timer.resume()
	_clock_usec += 1000000
	check(timer.elapsed_usec() == 11000000, "Zen resumes elapsed time")
	timer.stop()
	var profile := SaveStore.new(directory.path_join("os08-records.json"))
	profile.record_mode(&"classic", 1000, &"", 7)
	profile.record_mode(&"survival", 1000, &"", 9)
	profile.record_mode(&"survival", 2000, &"", 12)
	profile.record_mode(&"zen", 1000, &"", 99)
	profile.set_preferred_mode(&"survival")
	check(profile.persist() == OK, "mode records persist")
	var restored := SaveStore.new(directory.path_join("os08-records.json"))
	check(restored.load_data() == OK and restored.best_for_duration(1000) == 7 and restored.best_for_mode(&"survival", 1000) == 9 and restored.best_for_mode(&"survival", 2000) == 12 and restored.best_for_mode(&"zen", 1000) == 0 and restored.preferred_mode() == &"survival", "mode records and preferences remain isolated")

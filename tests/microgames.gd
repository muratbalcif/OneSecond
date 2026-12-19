extends RefCounted

const IDS: Array[StringName] = [
	&"tap_target", &"color_choice", &"largest_shape", &"odd_shape", &"smallest_shape",
	&"swipe_direction", &"reverse_swipe", &"moving_target", &"perfect_timing", &"missing_number",
]
const ADVANCED_IDS: Array[StringName] = [
	&"color_memory", &"number_memory", &"dont_tap", &"double_tap", &"color_conflict",
	&"quick_math", &"count_objects", &"find_pair", &"arrow_hunt", &"escape_gap",
]
const CATALOG_IDS: Array[StringName] = [
	&"hold_release", &"drag_to_target", &"dodge_obstacle", &"multi_touch", &"sequence_tap",
	&"mirror_match", &"missing_piece", &"gravity_switch", &"flash_target", &"rule_switch",
]
const QUICK_IDS: Array[StringName] = [
	&"biggest_number", &"even_odd", &"true_false", &"shadow_match", &"which_changed", &"count_flashes",
	&"follow_the_eyes", &"sort_left_right", &"opposite_color_side", &"stop_the_bar", &"catch_falling",
	&"word_color_match",
]
const OS45_IDS: Array[StringName] = preload("res://tests/os45_games.gd").IDS
const LEVELS: Array[int] = [
	1, 1, 1, 1, 1, 1, 4, 3, 3, 3, 3, 3, 1, 1, 4, 3, 2, 3, 3, 3,
	3, 2, 3, 3, 3, 3, 3, 4, 2, 5, 2, 2, 3, 2, 3, 3, 2, 3, 3, 3, 2, 3, 4, 4, 3, 3, 5, 3, 3, 4, 4, 3, 4, 4, 4, 5, 5, 5,
]
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(360, 640), Vector2i(390, 844), Vector2i(412, 915), Vector2i(540, 960),
	Vector2i(720, 1280), Vector2i(1080, 1920), Vector2i(1080, 2400),
	Vector2i(1170, 2532), Vector2i(1440, 3200),
]

var _runner: Node
var _check: Callable
var _host: Control
var _clock_usec: int
var _round: RoundController
var _round_id: int
var _outcomes: Array[Array] = []


func _init(runner: Node, check: Callable) -> void:
	_runner = runner
	_check = check


func run() -> void:
	var rules := load("res://data/game_rules.tres") as GameRules
	var registry: MiniGameRegistry = rules.registry
	var ids: Array[StringName] = []
	for definition: MiniGameDefinition in registry.definitions:
		ids.append(definition.id)
	_check.call(ids.size() == 83 and registry.is_valid() and (IDS + ADVANCED_IDS + CATALOG_IDS + QUICK_IDS + OS45_IDS + GameCatalog.OS46_GAMES).all(ids.has),
		"exactly eighty-three unique games are registered, including the original forty-two")
	_test_difficulty(registry, rules.difficulty.maximum_level)

	_host = Control.new()
	_host.size = Vector2(936, 1200)
	_runner.add_child(_host)
	_round = RoundController.new(RoundTimer.new(_now))
	_round.resolved.connect(_on_resolved)
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id in IDS:
			await _test_round(definition)
	_test_recognition()
	_test_numbers(registry.definitions[ids.find(&"missing_number")])
	var advanced := preload("res://tests/advanced_microgames.gd").new(_runner, _check)
	var previous_catalog := MiniGameRegistry.new()
	previous_catalog.definitions.assign(registry.definitions.filter(
		func(definition: MiniGameDefinition) -> bool: return definition.id in IDS + ADVANCED_IDS))
	await advanced.run(previous_catalog, ADVANCED_IDS)
	var catalog := preload("res://tests/os042_catalog.gd").new()
	await catalog.run(_runner, _check, registry)
	await preload("res://tests/os042_gestures.gd").new().run(_runner, _check, registry)
	await preload("res://tests/os042_motion.gd").new().run(_runner, _check, registry)
	await preload("res://tests/os042_puzzles.gd").new().run(_runner, _check, registry)
	await preload("res://tests/quick_microgames.gd").new().run(_runner, _check, registry)
	await _test_layouts(registry, rules)
	_host.queue_free()
	await _runner.get_tree().process_frame


func _test_difficulty(registry: MiniGameRegistry, maximum_level: int) -> void:
	var first := MiniGameSelector.new(3005)
	var second := MiniGameSelector.new(3005)
	var previous: StringName
	var valid: bool = true
	for level: int in range(1, maximum_level + 1):
		var available: Array[MiniGameDefinition] = registry.eligible(level)
		for iteration: int in range(24):
			var left: MiniGameDefinition = first.pick(registry, level)
			var right: MiniGameDefinition = second.pick(registry, level)
			valid = valid and left == right and first.next_seed() == second.next_seed() \
				and (available.size() == 1 or left.id != previous)
			previous = left.id
	_check.call(valid, "all levels preserve seeded selection and avoid eligible back-to-back repeats")
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id in GameCatalog.OS46_GAMES:
			continue # tests/os46_games.gd plays these at their own durations.
		var index: int = (IDS + ADVANCED_IDS + CATALOG_IDS + QUICK_IDS + OS45_IDS).find(definition.id)
		var expected: MiniGameDefinition.InputType = MiniGameDefinition.InputType.TAP
		match definition.id:
			&"swipe_direction", &"reverse_swipe", &"dodge_obstacle", &"follow_the_eyes", &"sort_left_right", \
					&"opposite_color_side":
				expected = MiniGameDefinition.InputType.SWIPE
			&"drag_to_target": expected = MiniGameDefinition.InputType.DRAG
			&"hold_release": expected = MiniGameDefinition.InputType.HOLD_RELEASE
			&"multi_touch": expected = MiniGameDefinition.InputType.MULTITOUCH
		_check.call(index >= 0 and definition.minimum_difficulty == LEVELS[index]
			and definition.maximum_difficulty >= maximum_level and definition.time_limit_ms == 1000
			and definition.input_type == expected,
			"%s has the expected difficulty, input type and 1000 ms budget" % definition.id)


func _test_round(definition: MiniGameDefinition) -> void:
	var game: BaseMiniGame = _prepare(definition)
	if game == null:
		return
	await _runner.get_tree().process_frame
	var signature: Array = _signature(game)
	_game_input(game, true)
	_check.call(_outcomes.is_empty() and _round.timer.remaining_ms() == 0,
		"%s ignores countdown input with the clock stopped" % definition.id)
	_round.start()

	var synthetic := InputEventMouseButton.new()
	synthetic.pressed = true
	synthetic.button_index = MOUSE_BUTTON_LEFT
	synthetic.device = InputEvent.DEVICE_ID_EMULATION
	synthetic.position = _target_point(game)
	_round.submit_input(synthetic)
	_check.call(_outcomes.is_empty(), "%s rejects emulated mouse input" % definition.id)

	_clock_usec += 110000
	_round.pause()
	var paused_elapsed: int = game.context.active_elapsed_usec()
	_clock_usec += 9000000
	_game_input(game, true)
	game.finish()
	_check.call(_outcomes.is_empty() and paused_elapsed == 110000
		and game.context.active_elapsed_usec() == paused_elapsed, "%s freezes active time and ignores paused input" % definition.id)
	_round.resume()
	_check.call(game.context.active_elapsed_usec() == paused_elapsed, "%s resumes without an elapsed-time jump" % definition.id)
	_game_input(game, true)
	_game_input(game, true)
	game.completed.emit({})
	_check.call(_outcomes == [[_round_id, true, &""]], "%s accepts a correct input exactly once" % definition.id)

	var previous: BaseMiniGame = game
	game = _prepare(definition)
	_check.call(game != null and signature == _signature(game), "%s reproduces its challenge for the same seed" % definition.id)
	if game == null:
		return
	_round.start()
	previous.completed.emit({})
	_check.call(_outcomes.is_empty(), "%s ignores a previous round signal" % definition.id)
	await _runner.get_tree().process_frame
	_check.call(not is_instance_valid(previous), "%s releases the previous scene after replacement" % definition.id)
	_game_input(game, false)
	if definition.id == &"tap_target":
		_check.call(_outcomes.is_empty(), "tap_target ignores touches outside its target")
	else:
		var expected: StringName = &"ROUND_WRONG_CHOICE"
		match definition.id:
			&"swipe_direction", &"reverse_swipe": expected = &"ROUND_WRONG_DIRECTION"
			&"moving_target": expected = &"ROUND_MISSED_TARGET"
			&"perfect_timing": expected = &"ROUND_BAD_TIMING"
		_check.call(_outcomes == [[_round_id, false, expected]], "%s fails incorrect input" % definition.id)

	if game is PerfectTiming:
		game = _prepare(definition)
		_round.start()
		await _runner.get_tree().process_frame
		_clock_usec += 950000
		_game_input(game, false)
		_check.call(_outcomes == [[_round_id, false, &"ROUND_BAD_TIMING"]],
			"perfect_timing rejects a late tap before the deadline")

	game = _prepare(definition)
	if game == null:
		return
	_round.start()
	_clock_usec += 1000000
	_round.submit_input(_touch(_target_point(game)))
	_round.poll()
	_check.call(_outcomes == [[_round_id, false, &"ROUND_TIMEOUT"]], "%s rejects a touch at the deadline" % definition.id)
	_round.dispose()


func _prepare(definition: MiniGameDefinition) -> BaseMiniGame:
	_round.dispose()
	_outcomes.clear()
	_round_id += 1
	var ready: bool = _round.prepare(MiniGameContext.new(
		definition, _round_id, definition.minimum_difficulty, 1984), _host)
	_check.call(ready, "%s instantiates and prepares" % definition.id)
	return _round.mini_game if ready else null


func _signature(game: BaseMiniGame) -> Array:
	if game is MissingNumber:
		return [game.sequence, game.answers, game.missing_index, game.correct_index]
	if game is ChoiceGrid:
		var correct: bool = game.correct_index in range(4)
		if game.context.definition.id in [&"largest_shape", &"smallest_shape"]:
			var factor: float = game.size_factors[game.correct_index]
			var extreme: float = game.size_factors.max() if game.context.definition.id == &"largest_shape" else game.size_factors.min()
			correct = correct and factor == extreme and game.size_factors.count(factor) == 1
		_check.call(correct, "%s has exactly one correct choice" % game.context.definition.id)
		return [game.correct_index, game.size_factors.duplicate()]
	if game is SwipeDirection:
		return [game.shown_direction, game.reverse]
	if game is MovingTarget:
		var bounded: bool = true
		for elapsed: int in range(0, 1000001, 20000):
			var center: Vector2 = game.center_at(elapsed)
			var radius: float = game.target_radius()
			bounded = bounded and game.play_area().encloses(
				Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))
		_check.call(bounded and game.target_radius() >= 75.0, "target stays inside the arena with a large hit radius")
		return [game.trajectory_phase, game.center_at(350000)]
	if game is PerfectTiming:
		_check.call(game.zone.x > 0.0 and game.zone.y < 1.0 and game.zone.y - game.zone.x >= 0.19,
			"timing zone is reachable and wide enough")
		return [game.zone]
	return [game.context.definition.id]


func _target_point(game: BaseMiniGame, correct: bool = true) -> Vector2:
	var local: Vector2 = Vector2(1, 1)
	if game is ChoiceGrid:
		local = game.cells[game.correct_index if correct else (game.correct_index + 1) % 4].get_center()
	elif game is MovingTarget:
		local = game.center_at(game.context.active_elapsed_usec()) if correct else game.play_area().position + Vector2.ONE
	elif game is PerfectTiming:
		local = game.play_area().get_center()
	elif correct and game.context.definition.id == &"tap_target":
		var target := game.get_node("Center/Target") as Control
		return target.get_global_transform_with_canvas() * (target.size * 0.5)
	return game.get_global_transform_with_canvas() * local


func _game_input(game: BaseMiniGame, correct: bool) -> void:
	if game is SwipeDirection:
		var direction: Vector2i = -game.shown_direction if game.reverse else game.shown_direction
		if not correct:
			direction = -direction
		var offset := Vector2(direction) * 145.0
		var mid: Vector2 = game.size * 0.5
		var transform: Transform2D = game.get_global_transform_with_canvas()
		_round.submit_input(_touch(transform * (mid - offset), true, 7))
		_round.submit_input(_touch(transform * (mid + offset), false, 7))
		return
	if game is PerfectTiming and correct and _round.timer.remaining_ms() > 0:
		var elapsed: int = game.context.active_elapsed_usec()
		var desired_usec: int = roundi((game.zone.x + game.zone.y) * 500000)
		if elapsed != 0 and desired_usec > elapsed:
			_clock_usec += desired_usec - elapsed
	_round.submit_input(_touch(_target_point(game, correct)))


func _test_recognition() -> void:
	var swipe := SwipeRecognizer.new()
	var center := Vector2(450, 550)
	var directions: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	var keys: Array[Key] = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
	for index: int in range(directions.size()):
		var direction: Vector2i = directions[index]
		var end: Vector2 = center + Vector2(direction) * 280.0
		swipe.accept(_touch(center, true, 3), _host)
		swipe.accept(_touch(center, true, 9), _host)
		_check.call(swipe.accept(_touch(end, false, 9), _host) == Vector2i.ZERO
			and swipe.accept(_touch(end, false, 3), _host) == direction
			and swipe.accept(_touch(end, false, 3), _host) == Vector2i.ZERO,
			"swipe %s owns one touch and resolves on release once" % direction)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = true
		mouse.position = center
		swipe.accept(mouse, _host)
		mouse = mouse.duplicate() as InputEventMouseButton
		mouse.pressed = false
		mouse.position = end
		var key := InputEventKey.new()
		key.physical_keycode = keys[index]
		key.pressed = true
		_check.call(swipe.accept(mouse, _host) == direction and swipe.accept(key, _host) == direction,
			"mouse and arrow key support %s" % direction)
	_check.call(SwipeRecognizer.classify(Vector2(20, 0), 1000.0) == Vector2i.ZERO
		and SwipeRecognizer.classify(Vector2(300, 290), 1000.0) == Vector2i.ZERO,
		"short and diagonal swipes are ignored")
	swipe.accept(_touch(center, true, 11), _host)
	swipe.reset()
	_check.call(swipe.accept(_touch(center + Vector2(300, 0), false, 11), _host) == Vector2i.ZERO,
		"gesture reset discards a previous contact release")
	swipe.accept(_touch(center, true, 1), _host)
	_check.call(swipe.accept(_touch(Vector2(450, 1300), false, 1), _host) == Vector2i.DOWN,
		"a swipe released outside the arena still counts")
	swipe.accept(_touch(center, true, 1), _host, 1000)
	_check.call(swipe.accept(_drag(center + Vector2(20, 0), 1), _host) == Vector2i.ZERO
		and swipe.accept(_drag(center + Vector2(200, 0), 2), _host) == Vector2i.ZERO
		and swipe.accept(_drag(center + Vector2(200, 0), 1), _host) == Vector2i.RIGHT
		and swipe.accepted_start_usec == 1000
		and swipe.accept(_drag(center + Vector2(400, 0), 1), _host) == Vector2i.ZERO
		and swipe.accept(_touch(center + Vector2(400, 0), false, 1), _host) == Vector2i.ZERO,
		"a swipe resolves once while the finger is still moving")


func _drag(point: Vector2, index: int) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	return event


func _test_numbers(definition: MiniGameDefinition) -> void:
	var valid: bool = true
	var positions: Dictionary = {}
	for seed_value: int in range(1000):
		var game := definition.scene.instantiate() as MissingNumber
		var level: int = 3 + seed_value % 3
		game.configure(MiniGameContext.new(definition, 1, level, seed_value))
		game.prepare()
		var step: int = game.sequence[1] - game.sequence[0]
		var answer: int = game.sequence[game.missing_index]
		var unique: Dictionary = {}
		for value: int in game.answers:
			unique[value] = true
		valid = valid and game.sequence.size() == 4 and step in range(1, level) \
			and game.sequence[2] - game.sequence[1] == step and game.sequence[3] - game.sequence[2] == step \
			and game.sequence[0] > 0 and game.sequence[3] <= 18 and unique.size() == 4 \
			and game.answers[game.correct_index] == answer and game.answers.count(answer) == 1
		positions[game.correct_index] = true
		game.free()
	_check.call(valid and positions.size() == 4,
		"1000 seeded arithmetic sequences have one answer and exercise all four positions")


func _test_layouts(registry: MiniGameRegistry, rules: GameRules) -> void:
	var viewport := SubViewport.new()
	_runner.add_child(viewport)
	var original_locale: String = TranslationServer.get_locale()
	var original_one_handed: bool = SettingsService.one_handed
	SettingsService.one_handed = false
	var scene := load("res://scenes/gameplay.tscn") as PackedScene
	for physical: Vector2i in RESOLUTIONS:
		# Canvas-items stretch expands the 1080-wide portrait reference to the device aspect.
		viewport.size = Vector2i(1080, roundi(physical.y * 1080.0 / physical.x))
		for locale: String in ["en", "tr"]:
			TranslationServer.set_locale(locale)
			var valid: bool = true
			var broken: String = ""
			for definition: MiniGameDefinition in registry.definitions:
				var entry := definition.duplicate() as MiniGameDefinition
				entry.minimum_difficulty = 1
				# Layout only: let OS45 games with longer minimum durations mount at the screen's 1 s rounds.
				entry.minimum_duration_ms = 1000
				entry.hard_minimum_duration_ms = 0
				entry.requires_color_discrimination = false
				var single := MiniGameRegistry.new()
				single.definitions.append(entry)
				var local_rules := rules.duplicate() as GameRules
				local_rules.registry = single
				var screen := scene.instantiate() as SafeScreen
				screen.set("rules", local_rules)
				viewport.add_child(screen)
				var controller := screen.get("controller") as GameController
				controller.set_process(false)
				await _runner.get_tree().process_frame
				await _runner.get_tree().process_frame
				var game: BaseMiniGame = controller.round.mini_game
				if game == null:
					print("LAYOUT_UNMOUNTED ", definition.id)
					valid = false
					screen.queue_free()
					await _runner.get_tree().process_frame
					continue
				var bounds := Rect2(Vector2.ZERO, game.size)
				var pause := screen.get("pause_button") as Control
				var world_bounds: Rect2 = game.get_global_transform_with_canvas() * bounds
				var pause_bounds: Rect2 = pause.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, pause.size)
				valid = valid and game.size.x >= 800 and game.size.y >= 900 \
					and not pause_bounds.intersects(world_bounds) \
					and pause_bounds.end.y <= viewport.size.y
				for child: Node in game.get_children():
					if child is Label:
						valid = valid and bounds.encloses(child.get_rect()) \
							and child.get_minimum_size().y <= child.size.y
				if game is ChoiceGrid:
					for cell: Rect2 in game.cells:
						valid = valid and bounds.encloses(cell) and cell.size.x >= 180
				if not valid and broken.is_empty():
					broken = "%s %s" % [definition.id, game.get("cells")]
				screen.queue_free()
				await _runner.get_tree().process_frame
			_check.call(valid, "all %s layouts fit %s under SafeScreen %s" % [locale, physical, broken])
	TranslationServer.set_locale(original_locale)
	SettingsService.one_handed = original_one_handed
	viewport.queue_free()


func _touch(point: Vector2, pressed: bool = true, index: int = 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	event.index = index
	return event


func _now() -> int:
	return _clock_usec


func _on_resolved(id: int, success: bool, reason: StringName) -> void:
	_outcomes.append([id, success, reason])

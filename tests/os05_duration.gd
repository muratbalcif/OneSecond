extends RefCounted

var _usec: int
var _outcomes: Array[Array] = []
const InvalidChallenge = preload("res://tests/invalid_challenge.gd")


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	check.call(RoundDuration.VALUES == [1000, 2000, 3000, 4000, 5000]
		and RoundDuration.normalize(2000.0) == 2000 and RoundDuration.normalize(4999.5) == 1000
		and RoundDuration.normalize("5000") == 1000 and RoundDuration.normalize(-1000) == 1000,
		"duration values are discrete and invalid values fall back to 1000 ms")
	var settings := RunConfiguration.new(4000, true, true)
	var session := GameSession.new(75, settings)
	settings.duration_ms = 2000
	session.configuration.duration_ms = 3000
	check.call(session.configuration.duration_ms == 4000,
		"an active run and its restart snapshot keep the original duration")

	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var round := RoundController.new(RoundTimer.new(_now))
	round.resolved.connect(_resolved)
	var id: int = 0
	var tap: MiniGameDefinition = registry.definitions[0]
	var dont: MiniGameDefinition
	var flash: MiniGameDefinition
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id == &"dont_tap":
			dont = definition
		elif definition.id == &"flash_target":
			flash = definition

	for duration: int in RoundDuration.VALUES:
		var duration_usec: int = duration * 1000
		for boundary: int in [-1, 0, 1]:
			id += 1
			_outcomes.clear()
			round.prepare(MiniGameContext.new(tap, id, 1, 21, duration), host)
			round.start()
			var correct_start: bool = round.timer.remaining_ms() == duration
			_usec += 100000
			round.pause()
			_usec += 9000000
			var frozen: bool = round.timer.remaining_ms() == duration - 100
			round.resume()
			_usec += duration_usec - 100000 + boundary
			var press := InputEventKey.new()
			press.physical_keycode = KEY_SPACE
			press.pressed = true
			round.submit_input(press)
			round.poll()
			var result: Array = [id, true, &""] if boundary < 0 else [id, false, &"ROUND_TIMEOUT"]
			check.call(correct_start and frozen and _outcomes == [result]
				and round.settled_elapsed_usec == mini(duration_usec, duration_usec + boundary),
				"%d ms boundary %+d uses exact active time and one outcome" % [duration, boundary])
			if boundary < 0:
				check.call(round.input_count == 1 and round.reaction_usec == duration_usec - 1,
					"%d ms input and reaction measurements exclude pause" % duration)
			round.dispose()

		id += 1
		_outcomes.clear()
		round.prepare(MiniGameContext.new(dont, id, dont.minimum_difficulty, 64, duration), host)
		round.start()
		_usec += duration_usec - 1
		round.poll()
		var pending: bool = _outcomes.is_empty()
		_usec += 1
		round.submit_input(InputEventScreenTouch.new())
		check.call(pending and _outcomes == [[id, true, &""]] and round.reaction_usec == -1,
			"Don't Tap waits for all %d ms and excludes forced waiting" % duration)
		round.dispose()

	id += 1
	_outcomes.clear()
	round.prepare(MiniGameContext.new(flash, id, flash.minimum_difficulty, 479, 5000), host)
	round.start()
	var flash_game := round.mini_game as FlashTarget
	_usec += flash_game.appearance_usec + 50000
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = flash_game.get_global_transform_with_canvas() * flash_game.target_center()
	round.submit_input(touch)
	check.call(_outcomes == [[id, true, &""]] and round.reaction_usec == 50000
		and round.settled_elapsed_usec == flash_game.appearance_usec + 50000
		and round.reaction_window_usec == 5000000 - flash_game.appearance_usec,
		"delayed target records reaction from its actionable cue")
	round.dispose()

	id += 1
	_outcomes.clear()
	round.prepare(MiniGameContext.new(tap, id, 1, 479, 4000), host)
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	round.start()
	_usec += 50000
	var ignore := InputEventScreenTouch.new()
	ignore.pressed = true
	ignore.position = Vector2(1, 1)
	round.submit_input(ignore)
	var pending_after_miss: bool = _outcomes.is_empty()
	_usec += 750000
	var hit := InputEventKey.new()
	hit.physical_keycode = KEY_SPACE
	hit.pressed = true
	round.submit_input(hit)
	check.call(pending_after_miss and _outcomes == [[id, true, &""]] and round.reaction_usec == 800000
		and round.input_count == 2, "an ignored early press does not become the successful reaction time")
	round.dispose()

	_test_fallback(runner, check, tap, host)
	_test_practice_and_combo(runner, check, tap, host)
	host.queue_free()
	await runner.get_tree().process_frame


func _test_fallback(runner: Node, check: Callable, tap: MiniGameDefinition, host: Control) -> void:
	var invalid := tap.duplicate() as MiniGameDefinition
	invalid.id = &"test_invalid"
	var scene := PackedScene.new()
	var fixture := InvalidChallenge.new()
	scene.pack(fixture)
	fixture.free()
	invalid.scene = scene
	var rules := GameRules.new()
	rules.registry = MiniGameRegistry.new()
	rules.registry.definitions.assign([invalid, tap])
	rules.difficulty = DifficultyManager.new()
	var seed_value: int = 0
	while seed_value < 100 and MiniGameSelector.new(seed_value).pick(rules.registry, 1) != invalid:
		seed_value += 1
	InvalidChallenge.attempts = 0
	var controller := GameController.new()
	runner.add_child(controller)
	controller.set_process(false)
	controller.begin(rules, host, seed_value, false, RunConfiguration.new(3000))
	check.call(controller.session.phase == GameState.Phase.COUNTDOWN
		and controller.round.mini_game.context.definition == tap
		and controller.round.mini_game.context.duration_ms == 3000
		and InvalidChallenge.attempts == GameController.GENERATION_ATTEMPTS,
		"an invalid challenge retries three derived seeds and falls back at the selected duration")
	controller.free()


func _test_practice_and_combo(runner: Node, check: Callable, tap: MiniGameDefinition, host: Control) -> void:
	var rules := GameRules.new()
	rules.countdown_ms = 0
	rules.feedback_ms = 0
	rules.registry = MiniGameRegistry.new()
	rules.registry.definitions.append(tap)
	rules.difficulty = DifficultyManager.new()
	var history := PerformanceAnalyzer.new()
	for index: int in range(8):
		var sample := RoundPerformance.new()
		sample.id = tap.id
		sample.category = tap.category
		sample.duration_ms = 4000
		sample.success = true
		sample.active_usec = 50000
		sample.reaction_usec = 50000
		history.record(sample)
	for practice: bool in [false, true]:
		var controller := GameController.new()
		controller.round = RoundController.new(RoundTimer.new(_now))
		controller._phase_timer = RoundTimer.new(_now)
		runner.add_child(controller)
		controller.set_process(false)
		controller.performance.restore_profiles(history.export_profiles())
		controller.begin(rules, host, 49, false, RunConfiguration.new(4000, false, practice))
		var valid: bool = controller.current_difficulty == 1
		for win: int in range(5):
			controller._process(0.0)
			var press := InputEventKey.new()
			press.physical_keycode = KEY_SPACE
			press.pressed = true
			_usec += 40000
			controller.submit_input(press)
			controller.round.mini_game.completed.emit({})
			valid = valid and controller.scoring.score == win + 1 and controller.round.mini_game.context.duration_ms == 4000
			valid = valid and controller.round.timer.duration_usec() == 4000000
			if win < 4:
				controller._process(0.0)
				if win == 0:
					valid = valid and controller.current_difficulty == (2 if practice else 1)
		check.call(valid and controller.combo.key == &"COMBO_NICE"
			and controller.performance.summary().longest_streak == 5,
			"%s holds duration and awards exactly five points at the first combo" % ("Practice" if practice else "Classic"))
		controller.free()


func matrix(runner: Node, check: Callable, rules: GameRules) -> void:
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var round := RoundController.new(RoundTimer.new(_now))
	var refs: Array[WeakRef] = []
	var count: int = 0
	var valid: bool = true
	var covered: Dictionary = {}
	for duration: int in RoundDuration.VALUES:
		for level: int in range(1, DifficultyManager.DEFAULT_THRESHOLDS.size() + 1):
			for definition: MiniGameDefinition in rules.registry.eligible(level, true, duration, true):
				count += 1
				var candidate := MiniGameContext.new(definition, count, level, 1984, duration)
				var ready: bool = round.prepare(candidate, host)
				if ready:
					covered[definition.id] = true
					round.start()
					valid = valid and round.timer.duration_usec() == duration * 1000
					refs.append(weakref(round.mini_game))
				else:
					check.call(false, "%s is solvable at level %d and duration %d ms" % [definition.id, level, duration])
					valid = false
				round.dispose()
				if count % 32 == 0:
					await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	var released: bool = refs.all(func(reference: WeakRef) -> bool: return reference.get_ref() == null)
	check.call(valid and covered.size() == 58 and count == refs.size() and released and host.get_child_count() == 0,
		"matrix: %d eligible game/duration/level combinations prepared, started and released" % count)
	host.queue_free()
	await runner.get_tree().process_frame


func _now() -> int:
	return _usec


func _resolved(id: int, success: bool, reason: StringName) -> void:
	_outcomes.append([id, success, reason])

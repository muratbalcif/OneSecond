extends RefCounted

## Seeded solvability plus correct/wrong input for the twelve quick microgames.

var _clock_usec: int
var _outcomes: Array[Array] = []


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var round := RoundController.new(RoundTimer.new(_now))
	round.resolved.connect(func(_id: int, success: bool, reason: StringName) -> void: _outcomes.append([success, reason]))
	var ids: Array = preload("res://tests/microgames.gd").QUICK_IDS
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id not in ids:
			continue
		var valid: bool = true
		var answers: Dictionary = {}
		for seed_value: int in range(120):
			var level: int = definition.minimum_difficulty + seed_value % 4
			for correct: bool in [true, false]:
				_outcomes.clear()
				if not round.prepare(MiniGameContext.new(definition, seed_value, level, seed_value), host):
					check.call(false, "%s prepares for seed %d" % [definition.id, seed_value])
					valid = false
					break
				var game: BaseMiniGame = round.mini_game
				var before: Array = game.shapes.duplicate() if game is QuickChoice else []
				round.start()
				if game is QuickChoice:
					answers[game.correct_index] = true
					if game.context.definition.id == &"which_changed":
						valid = valid and before != game.shapes
				var expected: Array = _drive(round, game, correct)
				valid = valid and _outcomes == [expected]
				round.dispose()
			await runner.get_tree().process_frame
		var spread: bool = definition.scene.resource_path.ends_with("quick_choice.tscn") == false or answers.size() >= 2
		check.call(valid and spread, "%s: 120 seeds are valid, accept the right input and fail the wrong one" % definition.id)
	host.queue_free()
	await runner.get_tree().process_frame


func _drive(round: RoundController, game: BaseMiniGame, correct: bool) -> Array:
	var transform: Transform2D = game.get_global_transform_with_canvas()
	if game is QuickChoice:
		var cells: Array[Rect2] = game.cells
		var index: int = game.correct_index if correct else (game.correct_index + 1) % cells.size()
		round.submit_input(_touch(transform * cells[index].get_center()))
		return [true, &""] if correct else [false, &"ROUND_WRONG_CHOICE"]
	if game is SwipeRule:
		var direction: Vector2i = game.expected if correct else -game.expected
		var mid: Vector2 = game.size * 0.5
		round.submit_input(_touch(transform * (mid - Vector2(direction) * 145.0), true, 4))
		round.submit_input(_touch(transform * (mid + Vector2(direction) * 145.0), false, 4))
		return [true, &""] if correct else [false, &"ROUND_WRONG_DIRECTION"]
	if game is PerfectTiming:
		if correct:
			var middle: float = (game.zone.x + game.zone.y) * 0.5
			var share: float = middle * 0.5 if game is StopTheBar else middle
			_clock_usec += roundi(share * game.context.duration_ms * 1000.0)
		round.submit_input(_touch(transform * game.play_area().get_center()))
		return [true, &""] if correct else [false, &"ROUND_BAD_TIMING"]
	# WordColorMatch: tap on the "correct" pass, wait out the deadline on the "wrong" one.
	var matching: bool = game.matching
	if correct:
		round.submit_input(_touch(transform * (game.size * 0.5)))
		return [true, &""] if matching else [false, &"ROUND_FORBIDDEN_TAP"]
	_clock_usec += game.context.duration_ms * 1000
	round.poll()
	return [true, &""] if not matching else [false, &"ROUND_TIMEOUT"]


func _touch(point: Vector2, pressed: bool = true, index: int = 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	event.index = index
	return event


func _now() -> int:
	return _clock_usec

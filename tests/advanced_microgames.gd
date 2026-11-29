extends RefCounted

var _runner: Node
var _check: Callable
var _host: Control
var _round: RoundController
var _now_usec: int
var _id: int
var _outcomes: Array[Array] = []


func _init(runner: Node, check: Callable) -> void:
	_runner = runner
	_check = check


func run(registry: MiniGameRegistry, ids: Array[StringName]) -> void:
	_host = Control.new()
	_host.size = Vector2(936, 1200)
	_runner.add_child(_host)
	_round = RoundController.new(RoundTimer.new(_now))
	_round.resolved.connect(_resolved)
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id != &"tap_target":
			_test_generation(definition)
		if definition.id in ids:
			await _test_round(definition)
			if definition.id == &"dont_tap":
				_test_scoring(definition)
			if definition.id in [&"color_memory", &"number_memory"]:
				_test_memory_countdown(definition)
	_host.queue_free()
	await _runner.get_tree().process_frame


func _test_generation(definition: MiniGameDefinition) -> void:
	var valid: bool = true
	var variants: Dictionary = {}
	for seed_value: int in range(1000):
		var level: int = definition.minimum_difficulty + seed_value % (6 - definition.minimum_difficulty)
		var game := definition.scene.instantiate() as BaseMiniGame
		var same := definition.scene.instantiate() as BaseMiniGame
		for instance: BaseMiniGame in [game, same]:
			instance.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			instance.size = Vector2(936, 1200)
			instance.configure(MiniGameContext.new(definition, 1, level, seed_value))
			valid = instance.prepare() and valid
		var signature: Array = _signature(game)
		variants[hash(signature)] = true
		valid = valid and signature == _signature(same) and _valid_generated(game, level)
		game.free()
		same.free()
	var expected_variation: bool = definition.id not in [&"dont_tap", &"double_tap"]
	_check.call(valid and (variants.size() > 1 or not expected_variation),
		"%s reproduces valid challenges over 1000 seeds" % definition.id)


func _signature(game: BaseMiniGame) -> Array:
	if game is MemoryChoice:
		return [game.answer, game.answers, game.correct_index]
	if game is ColorConflict:
		return [game.word_index, game.ink_index, game.answers]
	if game is NumericChallenge:
		return [game.operation, game.operands, game.answer, game.answers, game.object_slots]
	if game is FindPair:
		return [game.marks]
	if game is ArrowHunt:
		return [game.rows, game.columns, game.common_direction, game.odd_direction, game.correct_index]
	if game is EscapeGap:
		return [game.safe_lane]
	if game is MissingNumber:
		return [game.sequence, game.answers, game.missing_index]
	if game is ChoiceGrid:
		return [game.correct_index, game.size_factors, game.get("_color")]
	if game is SwipeDirection:
		return [game.shown_direction]
	if game is MovingTarget:
		return [game.trajectory_phase, game.center_at(500000)]
	if game is PerfectTiming:
		return [game.zone]
	return [game.context.definition.id]


func _valid_answers(options: Array[int], index: int, answer: int) -> bool:
	if options.size() != 4 or index < 0 or index >= 4 or options[index] != answer:
		return false
	for option: int in options:
		if options.count(option) != 1:
			return false
	return true


func _valid_generated(game: BaseMiniGame, level: int) -> bool:
	if game is MemoryChoice:
		var valid: bool = _valid_answers(game.answers, game.correct_index, game.answer)
		if game.context.definition.id == &"color_memory":
			return valid and game.answers.min() == 0 and game.answers.max() == 3
		return valid and (game.answers.min() >= 10 if level >= 5 else game.answers.max() <= 9)
	if game is ColorConflict:
		return game.word_index != game.ink_index and _valid_answers(game.answers, game.correct_index, game.ink_index)
	if game is NumericChallenge:
		return _valid_numeric(game, level)
	if game is FindPair:
		var repeats: int = 0
		for mark: int in game.marks:
			var occurrences: int = game.marks.count(mark)
			if occurrences > 2:
				return false
			repeats += int(occurrences == 2)
		return game.marks.size() == 4 and repeats == 2
	if game is ArrowHunt:
		var odd: int = 0
		for index: int in range(game.cells.size()):
			odd += int(game.direction_at(index) != game.common_direction)
		return odd == 1 and game.rows == (3 if level >= 5 else 2) \
			and game.columns == (3 if level >= 4 else 2)
	if game is EscapeGap:
		return game.safe_lane in range(EscapeGap.LANES) and EscapeGap.LANES == 3
	if game is MissingNumber:
		return game.answers.count(game.sequence[game.missing_index]) == 1
	if game is ChoiceGrid:
		return game.cells.size() == 4 and game.correct_index in range(4)
	if game is SwipeDirection:
		return game.shown_direction in SwipeDirection.DIRECTIONS
	if game is MovingTarget:
		for elapsed: int in [0, 250000, 500000, 750000, 1000000]:
			var radius: float = game.target_radius()
			if not game.play_area().encloses(Rect2(game.center_at(elapsed) - Vector2.ONE * radius,
					Vector2.ONE * radius * 2.0)):
				return false
	if game is PerfectTiming:
		return game.zone.x > 0.0 and game.zone.y < 1.0 and game.zone.y > game.zone.x
	return true


func _valid_numeric(game: NumericChallenge, level: int) -> bool:
	if not _valid_answers(game.answers, game.correct_index, game.answer):
		return false
	if game.counting:
		if game.object_slots.size() != game.answer or not game.answer in range(2, mini(9, level + 4)):
			return false
		var bounds := Rect2(Vector2.ZERO, game.size)
		for slot: int in game.object_slots:
			var marker: Rect2 = game.object_rect(slot)
			if not bounds.encloses(marker) or game.object_slots.count(slot) != 1:
				return false
			for other: int in game.object_slots:
				if slot != other and marker.intersects(game.object_rect(other)):
					return false
			for cell: Rect2 in game.cells:
				if marker.intersects(cell):
					return false
		return true
	match game.operation:
		NumericChallenge.Operation.ADD:
			return game.answer == game.operands.x + game.operands.y
		NumericChallenge.Operation.SUBTRACT:
			return game.answer >= 0 and game.answer == game.operands.x - game.operands.y
		NumericChallenge.Operation.MULTIPLY:
			return level >= 5 and game.answer == game.operands.x * game.operands.y
	return false


func _test_round(definition: MiniGameDefinition) -> void:
	var game: BaseMiniGame = _prepare(definition)
	var correct: Vector2 = _point(game, true)
	var wrong: Vector2 = _point(game, false)
	_emit(game, wrong)
	_check.call(_outcomes.is_empty() and _round.timer.remaining_ms() == 0,
		"%s rejects preview input" % definition.id)
	if game is MemoryChoice:
		_check.call(game.preview.reference.visible and not game.preview.showing_choices
			and definition.minimum_preview_ms >= 1000, "%s previews only the reference" % definition.id)
	_round.start()
	if game is MemoryChoice:
		_check.call(not game.preview.reference.visible and game.preview.showing_choices,
			"%s hides its reference before active input" % definition.id)
	var synthetic := InputEventMouseButton.new()
	synthetic.position = game.get_global_transform_with_canvas() * correct
	synthetic.button_index = MOUSE_BUTTON_LEFT
	synthetic.pressed = true
	synthetic.device = InputEvent.DEVICE_ID_EMULATION
	_round.submit_input(synthetic)
	_check.call(_outcomes.is_empty(), "%s rejects emulated mouse presses" % definition.id)
	if game is DoubleTap:
		_emit(game, correct)
		_emit(game, correct, false)
		_emit(game, correct)
	elif game is FindPair:
		_emit(game, correct)
	_round.pause()
	_now_usec += 10000000
	_emit(game, wrong)
	_round.resume()
	_check.call(_outcomes.is_empty(), "%s ignores suspended input" % definition.id)
	if game is MemoryChoice:
		_check.call(not game.preview.reference.visible and game.preview.showing_choices,
			"%s remains hidden after resume" % definition.id)
	if game is DoubleTap:
		_check.call(game.taps == 1, "double_tap preserves progress and clears its held contact on pause")
	elif game is FindPair:
		_check.call(game.selection.first >= 0, "find_pair preserves its first selection on pause")
	_play_success(game, correct)
	_emit(game, wrong)
	game.completed.emit({})
	_check.call(_outcomes == [[_id, true, &""]], "%s settles one correct outcome" % definition.id)

	var prior: BaseMiniGame = game
	var feedback: Tween = prior.get("_feedback") if prior is EscapeGap else null
	game = _prepare(definition)
	_round.start()
	prior.completed.emit({})
	_check.call(_outcomes.is_empty(), "%s ignores stale outcomes" % definition.id)
	if feedback != null:
		_check.call(not feedback.is_valid(), "escape_gap cancels its active tween on disposal")
	await _runner.get_tree().process_frame
	_check.call(not is_instance_valid(prior), "%s frees its replaced scene" % definition.id)
	_emit(game, _point(game, false))
	var reason: StringName = &"ROUND_WRONG_CHOICE"
	match definition.id:
		&"dont_tap": reason = &"ROUND_FORBIDDEN_TAP"
		&"find_pair": reason = &"ROUND_WRONG_PAIR"
		&"escape_gap": reason = &"ROUND_WRONG_LANE"
	_check.call(_outcomes == [[_id, false, reason]], "%s fails bad input" % definition.id)

	game = _prepare(definition)
	_round.start()
	if game is DoubleTap:
		var target: Vector2 = _point(game, true)
		_emit(game, target)
		_emit(game, target)
		_emit(game, target, true, 1)
		_emit(game, target, false, 1)
		_check.call(game.taps == 0, "double_tap requires the owning contact to release")
		_emit(game, target, false)
		_check.call(game.taps == 1 and _outcomes.is_empty(), "double_tap ignores extra fingers and one tap cannot win")
	_now_usec += 1000000
	_emit(game, _point(game, false))
	_round.poll()
	var expected: Array = [_id, false, &"ROUND_TIMEOUT"]
	if game is DontTap:
		expected = [_id, true, &""]
	_check.call(_outcomes == [expected], "%s settles at the deadline before accepting input" % definition.id)
	_round.dispose()


func _play_success(game: BaseMiniGame, correct: Vector2) -> void:
	if game is DontTap:
		_now_usec += 999999
		_round.poll()
		_check.call(_outcomes.is_empty(), "dont_tap remains in play one microsecond before its deadline")
		_now_usec += 1
		_round.poll()
	elif game is DoubleTap:
		_emit(game, correct, false)
		_check.call(game.taps == 1, "double_tap discards a release from before suspension")
		_emit(game, correct, true, 1)
		_emit(game, correct, false, 1)
	elif game is FindPair:
		_emit(game, correct, true, 2)
		_emit(game, correct, false, 2)
		_check.call(_outcomes.is_empty(), "find_pair ignores selecting the same matching object again")
		var first: int = game.selection.first
		for index: int in range(game.marks.size()):
			if index != first and game.marks[index] == game.marks[first]:
				_emit(game, game.cells[index].get_center(), true, 2)
				return
	else:
		_emit(game, correct)


func _prepare(definition: MiniGameDefinition) -> BaseMiniGame:
	_round.dispose()
	_outcomes.clear()
	_id += 1
	var context := MiniGameContext.new(definition, _id, definition.minimum_difficulty, 781)
	_check.call(_round.prepare(context, _host), "%s instantiates and prepares" % definition.id)
	return _round.mini_game


func _point(game: BaseMiniGame, correct: bool) -> Vector2:
	if game is DoubleTap:
		return game.target_rect().get_center() if correct else Vector2.ONE
	if game is FindPair:
		for index: int in range(game.marks.size()):
			if (game.marks.count(game.marks[index]) == 2) == correct:
				return game.cells[index].get_center()
	if game is ChoiceGrid:
		return game.cells[game.correct_index if correct else (game.correct_index + 1) % game.cells.size()].get_center()
	if game is EscapeGap:
		return game.lane_rect(game.safe_lane if correct else (game.safe_lane + 1) % EscapeGap.LANES).get_center()
	return game.size * 0.5


func _emit(game: BaseMiniGame, point: Vector2, pressed: bool = true, index: int = 0) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = game.get_global_transform_with_canvas() * point
	touch.pressed = pressed
	touch.index = index
	_round.submit_input(touch)


func _test_memory_countdown(definition: MiniGameDefinition) -> void:
	var controller: GameController = _single_game_controller(definition)
	var memory := controller.round.mini_game as MemoryChoice
	_now_usec += 600000
	controller._process(0.0)
	_check.call(controller.session.phase == GameState.Phase.COUNTDOWN and memory.preview.reference.visible,
		"%s remains in preview beyond the standard countdown" % definition.id)
	controller.pause_round()
	_now_usec += 10000000
	controller.resume_round()
	_now_usec += 499999
	controller._process(0.0)
	_check.call(controller.session.phase == GameState.Phase.COUNTDOWN and memory.preview.reference.visible,
		"%s preserves the remaining preview while paused" % definition.id)
	_now_usec += 1
	controller._process(0.0)
	_check.call(controller.session.phase == GameState.Phase.PLAYING and not memory.preview.reference.visible
		and controller.round.timer.remaining_ms() == 1000, "%s hides preview before the full active budget starts" % definition.id)
	controller.free()


func _single_game_controller(definition: MiniGameDefinition) -> GameController:
	var game_rules := GameRules.new()
	game_rules.countdown_ms = 0
	game_rules.difficulty = DifficultyManager.new()
	game_rules.registry = MiniGameRegistry.new()
	var entry := definition.duplicate() as MiniGameDefinition
	entry.minimum_difficulty = 1
	game_rules.registry.definitions.append(entry)
	var controller := GameController.new()
	controller.round = RoundController.new(RoundTimer.new(_now))
	controller._phase_timer = RoundTimer.new(_now)
	_runner.add_child(controller)
	controller.set_process(false)
	controller.begin(game_rules, _host, 1214)
	return controller


func _test_scoring(definition: MiniGameDefinition) -> void:
	var controller: GameController = _single_game_controller(definition)
	controller._process(0.0)
	_now_usec += 1000000
	controller.round.poll()
	controller.round.poll()
	controller.round.mini_game.completed.emit({})
	_check.call(controller.scoring.score == 1 and controller.session.phase == GameState.Phase.ROUND_SUCCESS,
		"dont_tap deadline awards exactly one point through GameController")
	controller.free()


func _now() -> int:
	return _now_usec


func _resolved(id: int, success: bool, reason: StringName) -> void:
	_outcomes.append([id, success, reason])

extends RefCounted

const IDS: Array[StringName] = [&"sequence_tap", &"mirror_match", &"missing_piece", &"rule_switch"]

var _check: Callable
var _host: Control
var _round: RoundController
var _id: int
var _clock: int
var _results: Array[Array] = []


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	_check = check
	_host = Control.new()
	_host.size = Vector2(936.0, 1200.0)
	runner.add_child(_host)
	_round = RoundController.new(RoundTimer.new(_now))
	_round.resolved.connect(_resolved)
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id in IDS:
			_test_generation(definition)
			_test_play(definition)
			await runner.get_tree().process_frame
	_host.queue_free()
	await runner.get_tree().process_frame


func _test_generation(definition: MiniGameDefinition) -> void:
	var valid: bool = true
	var variations: Dictionary = {}
	for seed_value: int in range(1000):
		var level: int = 3 + seed_value % 3
		var first: ChoiceGrid = _generate(definition, level, seed_value)
		var second: ChoiceGrid = _generate(definition, level, seed_value)
		var signature: Array = _signature(first)
		variations[hash(signature)] = true
		valid = valid and signature == _signature(second) and _is_valid(first, level)
		first.free()
		second.free()
	_check.call(valid and variations.size() > 1, "%s produces valid, reproducible challenges across 1000 seeds" % definition.id)


func _generate(definition: MiniGameDefinition, level: int, seed_value: int) -> ChoiceGrid:
	var game := definition.scene.instantiate() as ChoiceGrid
	game.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	game.size = _host.size
	game.configure(MiniGameContext.new(definition, 1, level, seed_value))
	game.prepare()
	return game


func _signature(game: ChoiceGrid) -> Array:
	if game is SequenceTap:
		return [game.order]
	if game is MirrorMatch:
		return [game.reference, game.flip, game.options, game.correct_index]
	if game is MissingPiece:
		return [game.pattern, game.options, game.hole, game.correct_index]
	var rule_game := game as RuleSwitch
	return [rule_game.shapes, rule_game.ranks, rule_game.initial_rule, rule_game.final_rule,
		rule_game.switch_usec, game.correct_index]


func _is_valid(game: ChoiceGrid, level: int) -> bool:
	if game is SequenceTap:
		var expected_size: int = 3 if level >= 5 else 2
		if game.order.size() != expected_size:
			return false
		for step: int in range(expected_size):
			if game.order.count(step) != 1:
				return false
		return true
	if game is MirrorMatch:
		if game.options.size() != 4 or (level < 5 and game.flip != MirrorMatch.FLIP_X):
			return false
		for option: PackedInt32Array in game.options:
			if game.options.count(option) != 1:
				return false
		var answer: PackedInt32Array = MirrorMatch.transform_motif(game.reference, game.flip)
		return answer != game.reference and game.options[game.correct_index] == answer
	if game is MissingPiece:
		if game.span != (3 if level >= 5 else 2) or game.pattern.count(-1) != 1:
			return false
		for index: int in range(game.pattern.size()):
			var expected: int = game.symbols[(floori(float(index) / game.span) + index % game.span) % 2]
			if index == game.hole:
				if game.options[game.correct_index] != expected:
					return false
			elif game.pattern[index] != expected:
				return false
		for option: int in range(4):
			if game.options.count(option) != 1:
				return false
		return true
	var rule_game := game as RuleSwitch
	for value: int in range(4):
		if rule_game.shapes.count(value) != 1 or rule_game.ranks.count(value) != 1:
			return false
	return rule_game.answer_for(rule_game.initial_rule) != game.correct_index \
		and rule_game.answer_for(rule_game.final_rule) == game.correct_index \
		and rule_game.switch_usec >= 170000 and rule_game.switch_usec <= 240000


func _test_play(definition: MiniGameDefinition) -> void:
	var game: ChoiceGrid = _prepare(definition)
	if game is SequenceTap:
		_test_sequence(game)
	elif game is RuleSwitch:
		_test_rule(game)
	else:
		_tap(game, game.correct_index)
		_check_outcome(true, &"", "%s accepts its correct answer" % definition.id)
		game = _prepare(definition)
		_tap(game, (game.correct_index + 1) % game.cells.size())
		_check_outcome(false, &"ROUND_WRONG_CHOICE", "%s rejects a distractor" % definition.id)

	game = _prepare(definition)
	_clock += 1000000
	_tap(game, game.correct_index)
	_round.poll()
	_check_outcome(false, &"ROUND_TIMEOUT", "%s times out at the round deadline exactly once" % definition.id)
	_round.dispose()


func _test_sequence(game: SequenceTap) -> void:
	var first: int = game.order.find(0)
	var second: int = game.order.find(1)
	var third: int = game.order.find(2)
	_tap(game, first)
	_tap(game, second, true, 8)
	_tap(game, second, false, 8)
	_check.call(game.completed_steps == 1 and _results.is_empty(), "sequence_tap requires distinct physical presses")
	_tap(game, first, false)
	_tap(game, first)
	_check.call(game.completed_steps == 1 and _results.is_empty(), "sequence_tap ignores completed targets")
	_round.pause()
	_clock += 2000000
	_tap(game, second)
	_round.resume()
	_check.call(game.completed_steps == 1, "sequence_tap preserves progress and clears a pending contact on suspension")
	_tap(game, second)
	_tap(game, second, false)
	_tap(game, third)
	_check_outcome(true, &"", "sequence_tap finishes only after the full order")
	var definition: MiniGameDefinition = game.context.definition
	game = _prepare(definition) as SequenceTap
	_tap(game, game.order.find(1))
	_check_outcome(false, &"ROUND_WRONG_SEQUENCE", "sequence_tap rejects incorrect order")


func _test_rule(game: RuleSwitch) -> void:
	var definition: MiniGameDefinition = game.context.definition
	_clock += game.switch_usec - 1
	game._process(0.0)
	_check.call(not game.switched, "rule_switch retains the initial rule until its exact deadline")
	_round.pause()
	_clock += 2000000
	game._process(0.0)
	_check.call(not game.switched, "rule_switch freezes pending transition during suspension")
	_round.resume()
	_clock += 1
	game._process(0.0)
	var active_rule: int = game.final_rule
	game._process(0.0)
	_check.call(game.switched and game.final_rule == active_rule and not game.is_processing(),
		"rule_switch changes its rule exactly once")
	_tap(game, game.correct_index)
	_check_outcome(true, &"", "rule_switch accepts the final answer")
	game = _prepare(definition) as RuleSwitch
	_tap(game, game.correct_index)
	_check_outcome(false, &"ROUND_EARLY_TAP", "rule_switch fails taps before the switch")
	game = _prepare(definition) as RuleSwitch
	_clock += game.switch_usec
	_tap(game, game.answer_for(game.initial_rule))
	_check_outcome(false, &"ROUND_WRONG_RULE", "rule_switch rejects the initial answer after switching")


func _prepare(definition: MiniGameDefinition) -> ChoiceGrid:
	_round.dispose()
	_results.clear()
	_id += 1
	_check.call(_round.prepare(MiniGameContext.new(definition, _id, 5, 781), _host),
		"%s instantiates through RoundController" % definition.id)
	_round.start()
	return _round.mini_game as ChoiceGrid


func _check_outcome(success: bool, reason: StringName, message: String) -> void:
	_check.call(_results == [[_id, success, reason]], message)


func _tap(game: ChoiceGrid, slot: int, pressed: bool = true, finger: int = 4) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.pressed = pressed
	event.position = game.get_global_transform_with_canvas() * game.cells[slot].get_center()
	_round.submit_input(event)


func _now() -> int:
	return _clock


func _resolved(id: int, success: bool, reason: StringName) -> void:
	_results.append([id, success, reason])

extends RefCounted

const IDS: Array[StringName] = [&"dodge_obstacle", &"gravity_switch", &"flash_target"]

var _check: Callable
var _host: Control
var _round: RoundController
var _round_id: int
var _now_usec: int
var _outcomes: Array[Array] = []


func run(runner: Node, check: Callable, registry: MiniGameRegistry) -> void:
	_check = check
	_host = Control.new()
	_host.size = Vector2(936, 1200)
	runner.add_child(_host)
	_round = RoundController.new(RoundTimer.new(_now))
	_round.resolved.connect(_resolved)
	var definitions: Dictionary = {}
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id in IDS:
			definitions[definition.id] = definition
	_check.call(definitions.size() == IDS.size(), "all three elapsed-time challenges are registered")
	if definitions.size() == IDS.size():
		for id: StringName in IDS:
			_test_generation(definitions[id])
		_test_dodge(definitions[&"dodge_obstacle"])
		_test_gravity(definitions[&"gravity_switch"])
		_test_flash(definitions[&"flash_target"])
	_round.dispose()
	_host.queue_free()
	await runner.get_tree().process_frame


func _test_generation(definition: MiniGameDefinition) -> void:
	var valid: bool = true
	var signatures: Dictionary = {}
	for sample: int in range(1000):
		var level: int = definition.minimum_difficulty + sample % (6 - definition.minimum_difficulty)
		var first: BaseMiniGame = _standalone(definition, sample, level)
		var second: BaseMiniGame = _standalone(definition, sample, level)
		var signature: Array = _signature(first)
		signatures[hash(signature)] = true
		valid = valid and signature == _signature(second) and _is_reachable(first)
		first.free()
		second.free()
	_check.call(valid and signatures.size() > 1,
		"%s has reproducible and reachable challenges over 1000 seeds" % definition.id)


func _standalone(definition: MiniGameDefinition, seed_value: int, level: int) -> BaseMiniGame:
	var game := definition.scene.instantiate() as BaseMiniGame
	game.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	game.size = Vector2(936, 1200)
	game.configure(MiniGameContext.new(definition, 1, level, seed_value))
	game.prepare()
	return game


func _signature(game: BaseMiniGame) -> Array:
	if game is DodgeObstacle:
		return [game.starting_lane, game.blocked_neighbor, game.collision_usec]
	if game is GravitySwitch:
		return [game.initial_side, game.safe_side, game.travel_usec]
	if game is FlashTarget:
		return [game.appearance_usec, game.target_fraction]
	return []


func _is_reachable(game: BaseMiniGame) -> bool:
	if game is DodgeObstacle:
		var neighbor_is_safe: bool = game.is_safe(game.starting_lane - 1) or game.is_safe(game.starting_lane + 1)
		return neighbor_is_safe and not game.is_safe(game.starting_lane) \
			and game.collision_usec >= 820000 and game.collision_usec <= 920000
	if game is GravitySwitch:
		game.reversed_at_usec = game.travel_usec - 1
		var can_reverse_late: bool = game.arrival_usec() < 1000000 \
			and absf(absf(game.position_at(game.arrival_usec())) - 1.0) < 0.001
		game.reversed_at_usec = -1
		return can_reverse_late and game.arrival_usec() >= 430000 and game.arrival_usec() <= 500000
	if game is FlashTarget:
		var radius: float = game.target_radius()
		var marker := Rect2(game.target_center() - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		return game.play_area().encloses(marker) and game.appearance_usec >= 100000 \
			and game.appearance_usec + FlashTarget.FADE_USEC <= 385000
	return false


func _test_dodge(definition: MiniGameDefinition) -> void:
	var game := _mount(definition, 0) as DodgeObstacle
	_at(100000)
	_check.call(game.elapsed_usec == 0, "dodge obstacle waits for active gameplay")
	_now_usec = 0
	_round.start()
	_at(100000)
	var safe_direction: int = -1 if game.is_safe(game.starting_lane - 1) else 1
	var center: Vector2 = game.size * 0.5
	_touch(game, center, true)
	_round.pause()
	_at(500000)
	_check.call(game.elapsed_usec == 100000 and _outcomes.is_empty(), "dodge is frozen while suspended")
	_round.resume()
	_touch(game, center + Vector2.RIGHT * 160.0 * safe_direction, false)
	_check.call(_outcomes.is_empty(), "dodge discards the swipe started before suspension")
	_touch(game, center, true)
	_touch(game, center + Vector2.RIGHT * 160.0 * safe_direction, false)
	_check.call(_success(), "dodge settles on a fresh swipe into a safe lane")

	var center_seed: int = _seed_where(definition, func(candidate: DodgeObstacle) -> bool:
		return candidate.starting_lane == 1)
	game = _mount(definition, center_seed) as DodgeObstacle
	_round.start()
	center = game.size * 0.5
	_touch(game, center, true)
	_touch(game, center + Vector2.RIGHT * 160.0 * (game.blocked_neighbor - game.starting_lane), false)
	_check.call(_failure(&"ROUND_COLLISION"), "dodge fails a swipe into a blocked neighbor")

	game = _mount(definition, 0) as DodgeObstacle
	_round.start()
	_at(game.collision_usec - 1)
	_check.call(_outcomes.is_empty(), "dodge remains active until the collision timestamp")
	_at(game.collision_usec)
	_round.poll()
	_check.call(_failure(&"ROUND_COLLISION"), "dodge collision settles exactly once")


func _test_gravity(definition: MiniGameDefinition) -> void:
	var safe_seed: int = _seed_where(definition, func(candidate: GravitySwitch) -> bool:
		return candidate.initial_side == candidate.safe_side)
	var unsafe_seed: int = _seed_where(definition, func(candidate: GravitySwitch) -> bool:
		return candidate.initial_side != candidate.safe_side)
	var game := _mount(definition, safe_seed) as GravitySwitch
	_round.start()
	_at(100000)
	var frozen_position: float = game.ball_position
	_round.pause()
	_at(400000)
	_check.call(game.ball_position == frozen_position and _outcomes.is_empty(),
		"gravity switch freezes the ball while suspended")
	_round.resume()
	_at(300000 + game.travel_usec)
	_check.call(_success(), "gravity switch succeeds by waiting when the initial destination is safe")

	game = _mount(definition, safe_seed) as GravitySwitch
	_round.start()
	_at(1000000)
	_check.call(_success(), "gravity switch coarse polling keeps the earlier autonomous outcome")

	game = _mount(definition, unsafe_seed) as GravitySwitch
	_round.start()
	_at(game.travel_usec - 2)
	_touch(game, game.play_area().get_center(), true)
	var reversed_at: int = game.reversed_at_usec
	_touch(game, game.play_area().get_center(), false)
	_touch(game, game.play_area().get_center(), true, 1)
	_check.call(reversed_at == game.travel_usec - 2 and game.reversed_at_usec == reversed_at \
		and game.direction() == game.safe_side and _outcomes.is_empty(),
		"gravity switch reverses once and ignores a later press")
	_at(game.arrival_usec())
	_check.call(_success(), "gravity switch reaches safety after reversing near the obstacle")

	game = _mount(definition, unsafe_seed) as GravitySwitch
	_round.start()
	_now_usec = game.travel_usec
	_touch(game, game.play_area().get_center(), true)
	_check.call(_failure(&"ROUND_COLLISION"), "gravity switch collision wins over a tap at the same timestamp")


func _test_flash(definition: MiniGameDefinition) -> void:
	var game := _mount(definition, 0) as FlashTarget
	_touch(game, game.target_center(), true)
	_at(300000)
	_check.call(game.elapsed_usec == 0 and _outcomes.is_empty(), "flash target stays hidden during countdown")
	_now_usec = 0
	_round.start()
	_now_usec = game.appearance_usec - 1
	_touch(game, game.target_center(), true)
	_check.call(_failure(&"ROUND_EARLY_TAP"), "flash target rejects a tap before appearance")

	game = _mount(definition, 0) as FlashTarget
	_round.start()
	_at(game.appearance_usec - 1)
	var before_pause: int = _now_usec
	_round.pause()
	_at(before_pause + 600000)
	_check.call(game.elapsed_usec == before_pause and _outcomes.is_empty(), "flash target appearance freezes on pause")
	_round.resume()
	_now_usec += 1
	_touch(game, game.target_center(), true)
	_check.call(_success(), "flash target accepts a hit at the appearance threshold after resume")

	game = _mount(definition, 0) as FlashTarget
	_round.start()
	_now_usec = game.appearance_usec + FlashTarget.FADE_USEC
	_touch(game, game.play_area().position + Vector2.ONE, true)
	_check.call(_failure(&"ROUND_MISSED_TARGET"), "flash target rejects a miss after appearance")

	game = _mount(definition, 0) as FlashTarget
	_round.start()
	_now_usec = 1000000
	_touch(game, game.target_center(), true)
	_check.call(_failure(&"ROUND_TIMEOUT"), "flash target cannot score on an input at the round deadline")


func _mount(definition: MiniGameDefinition, seed_value: int) -> BaseMiniGame:
	_round.dispose()
	_now_usec = 0
	_round_id += 1
	_outcomes.clear()
	_round.prepare(MiniGameContext.new(definition, _round_id, definition.minimum_difficulty, seed_value), _host)
	return _round.mini_game


func _seed_where(definition: MiniGameDefinition, matches: Callable) -> int:
	for seed_value: int in range(100):
		var game: BaseMiniGame = _standalone(definition, seed_value, definition.minimum_difficulty)
		var accepted: bool = matches.call(game)
		game.free()
		if accepted:
			return seed_value
	return -1


func _touch(game: BaseMiniGame, point: Vector2, pressed: bool, index: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.position = game.get_global_transform_with_canvas() * point
	event.index = index
	event.pressed = pressed
	_round.submit_input(event)


func _at(usec: int) -> void:
	_now_usec = usec
	_round.poll()


func _success() -> bool:
	return _outcomes == [[_round_id, true, &""]]


func _failure(reason: StringName) -> bool:
	return _outcomes == [[_round_id, false, reason]]


func _now() -> int:
	return _now_usec


func _resolved(id: int, success: bool, reason: StringName) -> void:
	_outcomes.append([id, success, reason])

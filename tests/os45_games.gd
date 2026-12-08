extends RefCounted

## OS45 Phase B: 1000 seeded challenges per new game across every tier, determinism, and real input
## (correct play succeeds, a wrong tap fails with the game's reason) on 120 seeds per game.

const IDS: Array[StringName] = GameCatalog.OS45_GAMES

var _clock_usec: int
var _start_usec: int
var _outcomes: Array[Array] = []


func run(runner: Node, check: Callable, _directory: String) -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var round := RoundController.new(RoundTimer.new(_now))
	round.resolved.connect(func(_id: int, success: bool, reason: StringName) -> void: _outcomes.append([success, reason]))
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id not in IDS:
			continue
		var duration: int = definition.recommended_duration_ms
		var invalid: Array[int] = []
		var tiers: Dictionary = {}
		for seed_value: int in 1000:
			var level: int = definition.minimum_difficulty + seed_value % (11 - definition.minimum_difficulty)
			var context := MiniGameContext.new(definition, seed_value, level, seed_value, duration)
			if not round.prepare(context, host):
				invalid.append(seed_value)
			else:
				tiers[MiniGameDefinition.tier_for_difficulty(level)] = true
			round.dispose()
			if seed_value % 100 == 0:
				await runner.get_tree().process_frame
		var reachable: int = 4 - MiniGameDefinition.tier_for_difficulty(definition.minimum_difficulty)
		check.call(invalid.is_empty() and tiers.size() == reachable,
			"%s: 1000 seeds across every reachable tier generate one valid solution %s" % [definition.id, invalid.slice(0, 5)])
		check.call(_snapshot(round, host, definition, 77, 9) == _snapshot(round, host, definition, 77, 9)
			and _snapshot(round, host, definition, 77, 9) != _snapshot(round, host, definition, 78, 9),
			"%s: the same seed builds the same challenge" % definition.id)
		var played: bool = true
		for seed_value: int in 120:
			var level: int = definition.minimum_difficulty + seed_value % (11 - definition.minimum_difficulty)
			for correct: bool in [true, false]:
				_outcomes.clear()
				if not round.prepare(MiniGameContext.new(definition, seed_value, level, seed_value, duration), host):
					played = false
					continue
				round.start()
				_start_usec = _clock_usec
				var expected: Array = _drive(round, round.mini_game, correct)
				played = played and _outcomes == [expected]
				round.dispose()
			if seed_value % 30 == 0:
				await runner.get_tree().process_frame
		check.call(played, "%s: correct play succeeds and a wrong tap fails on 120 seeds" % definition.id)
	_outcomes.clear()
	var memory: MiniGameDefinition = registry.definitions.filter(func(d: MiniGameDefinition) -> bool: return d.id == &"path_memory")[0]
	round.prepare(MiniGameContext.new(memory, 5, 9, 5, 3000), host)
	round.start()
	_clock_usec += 3000 * 1000 + 1
	round.poll()
	check.call(_outcomes == [[false, &"ROUND_TIMEOUT"]], "multi-step games time out when the round ends unfinished")
	round.dispose()
	check.call(MemorySequence.path(SeededChoiceGenerator.seeded(1), 4, 6).size() == 6
		and MemorySequence.path(SeededChoiceGenerator.seeded(1), 2, 4).size() == 4, "path generation is bounded and always full length")
	_competitive_guards(check, registry, round, host)
	host.queue_free()
	await runner.get_tree().process_frame


## OS45 games stay out of Daily, Ranked, Duels and Quick Match until the server validates them.
func _competitive_guards(check: Callable, registry: MiniGameRegistry, round: RoundController, host: Control) -> void:
	var server: String = FileAccess.get_file_as_string("res://backend/src/competitive-runs/catalog.ts")
	var leaked: Array[String] = []
	for id: StringName in IDS:
		if id in DailyChallenge.RULESET_GAMES or RankedCatalog.supports(String(id), 3000) or server.contains("'%s'" % id) \
				or server.contains("\"%s\"" % id):
			leaked.append(String(id))
	check.call(leaked.is_empty() and not server.is_empty(), "no OS45 game is in Daily, the client ranked catalog or the server catalog %s" % [leaked])
	var definition: MiniGameDefinition = registry.definitions.filter(func(d: MiniGameDefinition) -> bool: return d.id == &"math_chain")[0]
	var context := MiniGameContext.new(definition, 1, 9, 1, 3000)
	context.challenge = {"microgame_id": "math_chain", "seed": "0123456789abcdef0123456789abcdef"}
	check.call(not round.prepare(context, host) and not definition.competitive, "a competitive round can never mount an OS45 game")
	round.dispose()
	var today := DailyChallenge.new("2026-12-09", 3000, true, true)
	var picked: Array = today.generate(registry).map(func(spec: DailyChallenge.RoundSpec) -> StringName: return spec.definition.id)
	check.call(not picked.is_empty() and picked.all(func(id: StringName) -> bool: return id not in IDS),
		"the Daily Challenge sequence is unchanged by the larger catalog")


func _snapshot(round: RoundController, host: Control, definition: MiniGameDefinition, seed_value: int, level: int) -> String:
	round.prepare(MiniGameContext.new(definition, seed_value, level, seed_value, definition.recommended_duration_ms), host)
	var game: BaseMiniGame = round.mini_game
	var text: String = var_to_str([game.get("correct_index"), game.get("labels"), game.get("shapes"), game.get("item_colors"),
		game.get("required"), game.get("numbers"), game.get("chain"), game.get("expression"), game.get("pieces"),
		game.get("phases"), game.get("zone_center")])
	round.dispose()
	return text


func _drive(round: RoundController, game: BaseMiniGame, correct: bool) -> Array:
	var transform: Transform2D = game.get_global_transform_with_canvas()
	if game is AdvancedMotion:
		var motion: AdvancedMotion = game
		var steps: Array = motion.solution() if correct else [motion.mistake()]
		for step: Array in steps:
			_clock_usec = _start_usec + int(step[0])
			round.submit_input(_touch(transform * Vector2(step[1])))
			round.submit_input(_touch(transform * Vector2(step[1]), false))
		return [true, &""] if correct else [false, StringName(steps[0][2])]
	var cells: Array[Rect2] = game.cells
	if game is AdvancedChoice:
		var index: int = game.correct_index if correct else (game.correct_index + 1) % cells.size()
		round.submit_input(_touch(transform * cells[index].get_center()))
		return [true, &""] if correct else [false, &"ROUND_WRONG_CHOICE"]
	var sequence: MemorySequence = game
	var taps: Array[int] = sequence.expected_taps()
	if correct:
		for index: int in taps:
			round.submit_input(_touch(transform * cells[index].get_center()))
			round.submit_input(_touch(transform * cells[index].get_center(), false))
		return [true, &""]
	# Wrong: an unlit cell for memory_grid, otherwise a later step tapped first.
	var wrong: int = taps[taps.size() - 1]
	if sequence.context.definition.id == &"memory_grid":
		for index: int in cells.size():
			if index not in taps:
				wrong = index
				break
	round.submit_input(_touch(transform * cells[wrong].get_center()))
	return [false, &"ROUND_WRONG_CELL" if sequence.context.definition.id == &"memory_grid" else &"ROUND_WRONG_SEQUENCE"]


func _touch(point: Vector2, pressed: bool = true) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	return event


func _now() -> int:
	return _clock_usec

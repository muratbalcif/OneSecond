extends RefCounted

## OS46 new games: 1000 seeded challenges per game over every tier and duration, the same question for the same seed,
## real touch input (correct play wins, a mistake loses with its own reason), touch size and both word languages.

const IDS: Array[StringName] = GameCatalog.OS46_GAMES
const MIN_TOUCH: float = 48.0

var _clock_usec: int
var _start_usec: int
var _outcomes: Array[Array] = []


func run(runner: Node, check: Callable, _directory: String) -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var round := RoundController.new(RoundTimer.new(func() -> int: return _clock_usec))
	round.resolved.connect(func(_id: int, success: bool, reason: StringName) -> void: _outcomes.append([success, reason]))
	var locale: String = TranslationServer.get_locale()
	var games: Array = registry.definitions.filter(func(d: MiniGameDefinition) -> bool: return d.id in IDS)
	check.call(games.size() == IDS.size() and IDS.size() >= 20, "%d new games are registered" % games.size())
	for definition: MiniGameDefinition in games:
		var invalid: Array = []
		var prints: Dictionary = {}
		var smallest: float = INF
		for seed_value: int in 1000:
			if seed_value % 500 == 0:
				TranslationServer.set_locale("tr" if seed_value else "en")
			var context: MiniGameContext = _context(definition, seed_value)
			if round.prepare(context, host):
				prints[round.fingerprint] = true
				if "cells" in round.mini_game:
					for cell: Rect2 in round.mini_game.cells:
						smallest = minf(smallest, minf(cell.size.x, cell.size.y))
			else:
				invalid.append([seed_value, context.difficulty, context.duration_ms])
			round.dispose()
			if seed_value % 100 == 0:
				await runner.get_tree().process_frame
		check.call(invalid.is_empty(), "%s: 1000 seeds generate a valid challenge %s" % [definition.id, invalid.slice(0, 5)])
		check.call(prints.size() >= 100, "%s: %d different questions in 1000 seeds" % [definition.id, prints.size()])
		check.call(smallest >= MIN_TOUCH, "%s: smallest touch target %.0f" % [definition.id, smallest])
		var problems: Array = []
		for seed_value: int in 120:
			if seed_value % 60 == 0:
				TranslationServer.set_locale("tr" if seed_value else "en")
			for correct: bool in [true, false]:
				_outcomes.clear()
				if not round.prepare(_context(definition, seed_value), host):
					problems.append([seed_value, "prepare"])
					continue
				round.start()
				_start_usec = _clock_usec
				var expected: Array = _drive(round, round.mini_game, correct)
				if not expected.is_empty() and _outcomes != [expected]:
					problems.append([seed_value, correct, expected, _outcomes.duplicate()])
				round.dispose()
			if seed_value % 30 == 0:
				await runner.get_tree().process_frame
		check.call(problems.is_empty(), "%s: correct play wins, a mistake loses %s" % [definition.id, problems.slice(0, 3)])
	TranslationServer.set_locale(locale)
	var unstable: Array = []
	for definition: MiniGameDefinition in registry.definitions:
		for seed_value: int in [3, 77, 1234]:
			var seen: Array = []
			for attempt: int in 2:
				# A different host size must not change the question.
				host.size = Vector2(936, 1200 - attempt * 200)
				round.prepare(_context(definition, seed_value), host)
				seen.append(round.fingerprint)
				round.dispose()
			if seen[0] != seen[1]:
				unstable.append(definition.id)
	host.size = Vector2(936, 1200)
	check.call(unstable.is_empty(), "every game repeats its question for the same seed %s" % [unstable])
	_large_text(check, round, host, registry)
	_rhythm_miss(check, round, host, games)
	_tracker_gap(check, round, host, games)
	_words(check)
	_competitive(check, registry)
	host.queue_free()
	await runner.get_tree().process_frame


func _context(definition: MiniGameDefinition, seed_value: int) -> MiniGameContext:
	var level: int = definition.minimum_difficulty + seed_value % (11 - definition.minimum_difficulty)
	var durations: Array = [1000, 2000, 3000, 4000, 5000].filter(
		func(value: int) -> bool: return value >= definition.minimum_duration_at(level))
	return MiniGameContext.new(definition, seed_value, level, seed_value, durations[seed_value % durations.size()])


func _drive(round: RoundController, game: BaseMiniGame, correct: bool) -> Array:
	var at: Transform2D = game.get_global_transform_with_canvas()
	if game is AdvancedChoice:
		var index: int = game.correct_index if correct else (game.correct_index + 1) % game.cells.size()
		_tap(round, at * game.cells[index].get_center())
		return [true, &""] if correct else [false, &"ROUND_WRONG_CHOICE"]
	var steps: Array = game.solution() if correct else game.mistake()
	if steps.is_empty():
		return []
	for step: Array in steps:
		_clock_usec = _start_usec + int(step[0])
		round.poll()
		var point: Vector2 = at * Vector2(step[1])
		if game is MultiSelect or step[2] is String and step[2] == "tap":
			_tap(round, point)
		elif step[2] is Vector2i:
			_clock_usec += 1000
			round.submit_input(_touch(point))
			_clock_usec += 30000
			round.submit_input(_drag(point, point + Vector2(step[2]) * 220.0))
			round.submit_input(_touch(point + Vector2(step[2]) * 220.0, false))
		elif step[2] == "press":
			round.submit_input(_touch(point))
		else:
			round.submit_input(_drag(point, point))
	return [true, &""] if correct else [false, steps[0].back()]


## At the largest in-game text size answers stay inside the board on the shortest supported screen.
func _large_text(check: Callable, round: RoundController, host: Control, registry: MiniGameRegistry) -> void:
	var outside: Array = []
	ArenaPremiumTheme.game_scale = 1.3
	host.size = Vector2(936, 1060)
	for definition: MiniGameDefinition in registry.definitions:
		for seed_value: int in 10:
			if not round.prepare(_context(definition, seed_value), host):
				outside.append([definition.id, "invalid"])
			elif "cells" in round.mini_game:
				var cells: Array = round.mini_game.cells
				for index: int in cells.size():
					if not Rect2(Vector2.ZERO, host.size).grow(1.0).encloses(cells[index]):
						outside.append([definition.id, cells[index]])
					for other: int in index:
						if cells[index].grow(-2.0).intersects(cells[other]):
							outside.append([definition.id, "overlap"])
			round.dispose()
	ArenaPremiumTheme.game_scale = 1.0
	host.size = Vector2(936, 1200)
	check.call(outside.is_empty(), "largest text keeps every answer on screen and apart %s" % [outside.slice(0, 4)])


func _rhythm_miss(check: Callable, round: RoundController, host: Control, games: Array) -> void:
	var rhythm: MiniGameDefinition = games.filter(func(d: MiniGameDefinition) -> bool: return d.id == &"rhythm_tap")[0]
	_outcomes.clear()
	round.prepare(MiniGameContext.new(rhythm, 9, 5, 9, 4000), host)
	round.start()
	_clock_usec += (round.mini_game.data["beats"][0] + round.mini_game.data["window"] + 5) * 1000
	round.poll()
	check.call(_outcomes == [[false, &"ROUND_MISSED_BEAT"]], "a beat that passes untouched ends the round %s" % [_outcomes])
	round.dispose()


## While discs trade places none may touch another, or the eye cannot follow them fairly.
func _tracker_gap(check: Callable, round: RoundController, host: Control, games: Array) -> void:
	var tracker: MiniGameDefinition = games.filter(func(d: MiniGameDefinition) -> bool: return d.id == &"multi_tracker")[0]
	var closest: float = INF
	for seed_value: int in 60:
		round.prepare(MiniGameContext.new(tracker, seed_value, 4 + seed_value % 7, seed_value, 3000), host)
		var game: CoordinationRound = round.mini_game
		for step: int in 80:
			var at: int = step * game.shuffle_ms() * 1000 / 80
			for left: int in game.data["count"]:
				for right: int in left:
					closest = minf(closest, game.disc_center(left, at).distance_to(game.disc_center(right, at)) / game.disc_radius())
		round.dispose()
	check.call(closest >= 2.0, "tracked discs never overlap while moving (%.2f radii)" % closest)


func _words(check: Callable) -> void:
	var problems: Array = []
	for locale: String in WordBank.WORDS:
		var bank: Dictionary = WordBank.WORDS[locale]
		var grouped: Array = []
		for group: Array in bank["groups"]:
			grouped.append_array(group)
			if group.size() < 5:
				problems.append([locale, "short group"])
		var paired: Array = []
		for pair: Array in bank["opposites"]:
			paired.append_array(pair)
		for list: Array in [bank["spell"], bank["scramble4"], bank["scramble5"], grouped, paired]:
			for word: String in list:
				if list.count(word) != 1:
					problems.append([locale, word])
		for word: String in bank["spell"]:
			for letter: String in word:
				if not bank["letters"].contains(letter):
					problems.append([locale, word, letter])
		for size: int in [4, 5]:
			for word: String in bank["scramble%d" % size]:
				if word.length() != size:
					problems.append([locale, word])
	check.call(problems.is_empty(), "word lists hold unique words of the right size %s" % [problems])


## New games stay out of Daily, Ranked, Duels and Quick Match until the server validates them.
func _competitive(check: Callable, registry: MiniGameRegistry) -> void:
	var server: String = FileAccess.get_file_as_string("res://backend/src/competitive-runs/catalog.ts")
	var leaked: Array = IDS.filter(func(id: StringName) -> bool:
		return id in DailyChallenge.RULESET_GAMES or RankedCatalog.supports(String(id), 3000) or server.contains(String(id)))
	check.call(leaked.is_empty() and not server.is_empty(), "no new game is in a competitive catalog %s" % [leaked])
	check.call(registry.definitions.filter(func(d: MiniGameDefinition) -> bool: return d.id in IDS).all(
		func(d: MiniGameDefinition) -> bool: return not d.competitive), "new games are marked as local only")
	var missing: Array = []
	for definition: MiniGameDefinition in registry.definitions:
		for key: String in [GameCatalog.title_key(definition.id), "LIBRARY_" + String(definition.family_id()).to_upper()]:
			for locale: String in ["en", "tr"]:
				var text: Translation = TranslationServer.get_translation_object(locale)
				if text == null or text.get_message(key).is_empty():
					missing.append([locale, key])
	check.call(missing.is_empty(), "every game has a title and a category name in both languages %s" % [missing])


func _tap(round: RoundController, point: Vector2) -> void:
	round.submit_input(_touch(point))
	round.submit_input(_touch(point, false))


func _touch(point: Vector2, pressed: bool = true) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	return event


func _drag(from: Vector2, to: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.position = to
	event.relative = to - from
	return event

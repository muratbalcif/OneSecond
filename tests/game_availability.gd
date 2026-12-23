extends RefCounted

## Every registered game reaches every mode it can work in, and both players of a match get the same ten games.
## GOLDEN rows were produced by the server (backend competitive-runs/catalog.ts and matchmaking/ai-bots.ts).

const SEED: String = "abcdef0123456789abcdef0123456789"
const GOLDEN: Array = [
	[[], ["drag_to_target", "map_route", "count_flashes", "precision_stop", "hidden_objects", "catch_falling", "block_count", "double_tap", "sequence_tap", "trace_path"],
		"c18d94a7cd2cf6fe8690d5cb3a70518c19278caf73cddbcd960f535b44f78397", [6, 571]],
	[["expert", 2000], ["drag_to_target", "count_flashes", "precision_stop", "catch_falling", "block_count", "double_tap", "sequence_tap", "flash_target", "gear_train", "memory_grid"],
		"6cf844b30efd38e6313886d79c4c15c0d2a157d54fde681a77f7f49aa3cc6bd4", [6, 571]],
]

var _check: Callable
var _runner: Node
var _registry: MiniGameRegistry


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	_registry = (load("res://data/game_rules.tres") as GameRules).registry
	_registration()
	_local_modes()
	_daily()
	_catalog()
	_sequences()
	await _same_question()
	await _match_screen()


func _ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for definition: MiniGameDefinition in _registry.definitions:
		ids.append(definition.id)
	return ids


func _registration() -> void:
	var ids: Array[StringName] = _ids()
	var scenes: Dictionary = {}
	for definition: MiniGameDefinition in _registry.definitions:
		scenes[definition.id] = definition.scene
	_check.call(ids.size() == 83 and scenes.size() == ids.size() and _registry.is_valid()
		and not scenes.values().has(null), "83 games are registered once each, all with a scene")


## A game counts for a mode when some level and round length of that mode can draw it.
func _reach(mode: StringName, durations: Array) -> Array[StringName]:
	var found: Array[StringName] = []
	for category: StringName in (GameModeRegistry.categories(_registry) if mode == &"category_master" else [&""]):
		for duration: int in durations:
			var run := RunConfiguration.new(duration, true, false, true, mode, category)
			for level: int in range(1, 11):
				for game: MiniGameDefinition in ModePolicy.eligible_for(_registry, run.snapshot(), level):
					if game.id not in found:
						found.append(game.id)
	return found


func _local_modes() -> void:
	for mode: StringName in [&"classic", &"survival", &"marathon", &"category_master", &"zen", &"extreme"]:
		var reached: Array[StringName] = _reach(mode, [1000] if mode in [&"zen", &"extreme"] else RoundDuration.VALUES)
		var missing: Array = []
		var unexplained: Array = []
		for definition: MiniGameDefinition in _registry.definitions:
			if definition.id in reached:
				continue
			missing.append(definition.id)
			if not (mode == &"zen" and ModePolicy.UNTIMED_INCOMPATIBLE.has(definition.id)) \
					and not (mode == &"extreme" and definition.minimum_duration_ms > 1000):
				unexplained.append(definition.id)
		_check.call(unexplained.is_empty(), "%s: %d of 83 games, the rest by an explicit rule %s" % [mode, reached.size(), missing])
	_check.call(_reach(&"zen", [1000]).size() == 83 - ModePolicy.UNTIMED_INCOMPATIBLE.size(),
		"Zen leaves out only the documented games, whatever the preferred round length")
	# The rule matches the mechanic: exactly the games that can be won by waiting for the deadline.
	var host := _host(Vector2(1000, 1300))
	var waiting: Array[StringName] = []
	for definition: MiniGameDefinition in _registry.definitions:
		for seed_value: int in 6:
			var round := RoundController.new()
			if round.prepare(MiniGameContext.new(definition, 1, maxi(5, definition.minimum_difficulty), seed_value, 5000), host) \
					and round.mini_game.deadline_policy() == BaseMiniGame.DeadlineOutcomePolicy.SUCCESS_IF_UNTOUCHED \
					and definition.id not in waiting:
				waiting.append(definition.id)
			round.dispose()
	waiting.sort()
	var ruled: Array = ModePolicy.UNTIMED_INCOMPATIBLE.keys()
	ruled.sort()
	_check.call(waiting == Array(ruled, TYPE_STRING_NAME, &"", null), "the Zen rule lists exactly the wait-to-win games %s" % [waiting])
	host.free()


func _daily() -> void:
	var seen: Dictionary = {}
	var repeats: int = 0
	for day: int in 400:
		var date: String = Time.get_date_string_from_unix_time(1767225600 + day * 86400)
		var ids: Array = DailyChallenge.new(date, 5000, true, true).generate(_registry).map(
			func(spec: DailyChallenge.RoundSpec) -> StringName: return spec.definition.id)
		for id: StringName in ids:
			seen[id] = int(seen.get(id, 0)) + 1
			repeats += int(ids.count(id) != 1)
	_check.call(repeats == 0 and seen.size() == _registry.eligible(5, true, 5000, true).size() and seen.size() == 83,
		"the local Daily draws from every game (%d) and never repeats one in a day" % seen.size())
	_check.call(DailyChallenge.new("2026-12-23", 3000).id.ends_with(":r2"), "the wider Daily draw has its own ruleset id")


func _catalog() -> void:
	var full: Array[String] = RankedCatalog.full_ids()
	var expected: Array = _ids().filter(func(id: StringName) -> bool: return not RankedCatalog.INCOMPATIBLE.has(id)).map(
		func(id: StringName) -> String: return String(id))
	var sorted: Array = full.duplicate()
	sorted.sort()
	expected.sort()
	_check.call(sorted == expected and full.size() == 76, "competitive catalog = every game except the documented ones (%d)" % full.size())
	var known: Array[StringName] = _ids()
	_check.call(RankedCatalog.INCOMPATIBLE.keys().all(func(id: StringName) -> bool: return id in known and not RankedCatalog.INCOMPATIBLE[id].is_empty()),
		"each competitive exclusion names a real game and a reason")
	var wrong: Array = []
	for definition: MiniGameDefinition in _registry.definitions:
		if RankedCatalog.seeded(String(definition.id)):
			if RankedCatalog.minimum_duration(String(definition.id)) != definition.minimum_duration_ms \
					or RankedCatalog.minimum_duration(String(definition.id), true) != maxi(definition.minimum_duration_ms, definition.hard_minimum_duration_ms):
				wrong.append(definition.id)
	_check.call(wrong.is_empty(), "catalog round minimums match the registry %s" % [wrong])
	var server: String = FileAccess.get_file_as_string("res://backend/src/competitive-runs/catalog.ts")
	var rows: Array = []
	var pattern := RegEx.create_from_string("\\['([a-z_]+)', (\\d+), (\\d+), (\\d+)\\]")
	for found: RegExMatch in pattern.search_all(server):
		rows.append([found.get_string(1), int(found.get_string(2)), int(found.get_string(3)), int(found.get_string(4))])
	_check.call(rows == Array(RankedCatalog.FULL_ROWS), "client and server list the same games in the same order")


func _sequences() -> void:
	for golden: Array in GOLDEN:
		var rules: Dictionary = {} if golden[0].is_empty() else MatchRules.full(MatchRules.make(golden[0][0], golden[0][1]))
		var games: Array[String] = RankedCatalog.full_ids() if rules.is_empty() else MatchRules.games(rules)
		var rounds: Array[Dictionary] = []
		for id: int in range(1, 11):
			rounds.append(RankedCatalog.challenge(SEED, id, games) if rules.is_empty() else MatchRules.challenges(SEED, rules)[id - 1])
		var bot: Dictionary = AiBots.simulate(SEED, "normal", 10, games, 0 if rules.is_empty() else int(rules["round_duration_ms"]))
		_check.call(rounds.map(func(row: Dictionary) -> String: return row["microgame_id"]) == golden[1]
			and rounds[9]["challenge_digest"] == golden[2] and [int(bot["score"]), int(bot["average_reaction_ms"])] == golden[3],
			"%s: same games, digests and bot as the server" % ["Ranked" if rules.is_empty() else golden[0]])
	var counts: Dictionary = {}
	var repeated: int = 0
	for index: int in 1500:
		var order: Array[String] = RankedCatalog.round_order(("fair:%d" % index).md5_text(), RankedCatalog.full_ids()).slice(0, 10)
		for id: String in order:
			counts[id] = int(counts.get(id, 0)) + 1
			repeated += int(order.count(id) != 1)
	var mean: float = 15000.0 / 76.0
	_check.call(repeated == 0 and counts.size() == 76 and counts.values().min() > mean * 0.7 and counts.values().max() < mean * 1.3,
		"1,500 matches: no game twice, all 76 drawn, %d-%d times each (mean %d)" % [counts.values().min(), counts.values().max(), roundi(mean)])
	var small: Array = []
	for difficulty: String in MatchRules.DIFFICULTIES:
		for duration: int in MatchRules.DURATIONS_MS:
			var pool: Array[String] = MatchRules.games(MatchRules.full(MatchRules.make(difficulty, duration)))
			if pool.size() < 10:
				small.append([difficulty, duration, pool.size()])
	_check.call(small.is_empty(), "every duel difficulty and round length has at least ten games %s" % [small])
	_check.call(MatchRules.parse({"difficulty": "hard", "round_duration_ms": 2000, "catalog": 3})["catalog"] == 3
		and not MatchRules.parse({"difficulty": "hard", "round_duration_ms": 2000}).has("catalog"),
		"the client plays the full catalog only when the server says the match uses it")


func _host(size: Vector2) -> Control:
	var host := Control.new()
	host.size = size
	_runner.add_child(host)
	return host


## Two players: different screen size and app language, same round. The question must be the same one.
func _same_question() -> void:
	var first := _host(Vector2(1000, 1300))
	var second := _host(Vector2(760, 900))
	var differs: Array = []
	var unbuildable: Array = []
	var saved: String = TranslationServer.get_locale()
	for definition: MiniGameDefinition in _registry.definitions:
		var id: String = String(definition.id)
		if not RankedCatalog.seeded(id):
			continue
		for difficulty: String in MatchRules.DIFFICULTIES:
			var rules: Dictionary = MatchRules.full(MatchRules.make(difficulty, 3000))
			var level: int = MatchRules.level(rules, definition)
			for index: int in 6:
				var challenge: Dictionary = RankedCatalog.challenge(("same:%d" % index).md5_text(), 1, [id] as Array[String], 3000)
				var built: Array = []
				for player: int in 2:
					TranslationServer.set_locale(["en", "tr"][player])
					for attempt: int in 12:
						var round := RoundController.new()
						var ok: bool = round.prepare(MiniGameContext.new(definition, 1, level,
							RankedCatalog.round_seed(challenge, attempt), 3000), [first, second][player])
						if ok:
							built.append([attempt, round.fingerprint])
						round.dispose()
						if ok:
							break
				if built.size() != 2:
					unbuildable.append([id, difficulty])
				elif built[0] != built[1]:
					differs.append([id, difficulty])
		await _runner.get_tree().process_frame
	TranslationServer.set_locale(saved)
	_check.call(differs.is_empty(), "both players get the same question in all 66 added games %s" % [differs])
	_check.call(unbuildable.is_empty(), "every added game can build a question at every difficulty %s" % [unbuildable])
	first.free()
	second.free()


## The real match screen over the full catalog: win, miss and timeout produce the evidence the server grades.
func _match_screen() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1080, 2337)
	_runner.add_child(view)
	var rules: Dictionary = MatchRules.full(MatchRules.make("normal", 1000))
	var screen := (load("res://scenes/ranked.tscn") as PackedScene).instantiate() as Control
	var seed_text: String = SEED
	# Three games without a scheduled failure of their own, so the third round really times out.
	var quiet: Array[String] = ["double_tap", "find_pair", "arrow_hunt", "count_objects", "moving_target", "mirror_match",
		"more_dots", "dice_total", "biggest_number", "even_odd", "closest_number", "true_false", "shadow_match"]
	for index: int in 200:
		seed_text = ("screen:%d" % index).md5_text()
		if MatchRules.challenges(seed_text, rules).slice(0, 3).all(func(row: Dictionary) -> bool: return row["microgame_id"] in quiet):
			break
	var ticket: RankedTicket = RankedTicket.local_ai(seed_text, "hard", "", rules)
	screen.set("ticket", ticket)
	view.add_child(screen)
	for round_id: int in range(1, 4):
		for frame: int in 400:
			if (screen.get("_session") as GameSession).round_id == round_id and (screen.get("_session") as GameSession).phase == GameState.Phase.PLAYING:
				break
			await _runner.get_tree().process_frame
		var game: BaseMiniGame = (screen.get("_round") as RoundController).mini_game
		if round_id == 1:
			_check.call(game != null and not game.competitive() and String(game.context.definition.id) == ticket.challenges[0]["microgame_id"]
				and game.context.difficulty == MatchRules.level(rules, game.context.definition)
				and game.context.seed_value == RankedCatalog.round_seed(ticket.challenges[0]), "the match screen mounts the drawn game with the shared seed and level")
			game.finish()
		elif round_id == 2:
			game.fail(&"ROUND_WRONG_CHOICE")
	for frame: int in 400:
		if (screen.get("_rounds") as Array).size() == 3:
			break
		await _runner.get_tree().process_frame
	var rounds: Array = screen.get("_rounds")
	var good: bool = rounds.size() == 3 and rounds[0]["outcome"] == "success" and rounds[0]["inputs"][0]["x"] == ticket.challenges[0]["expected"] \
		and rounds[0]["inputs"][0]["at_ms"] == rounds[0]["active_elapsed_ms"] and rounds[1]["outcome"] == "failed" \
		and rounds[1]["inputs"][0]["x"] != ticket.challenges[1]["expected"]
	_check.call(good, "a win sends the expected code, a miss another one, at the settle time")
	_check.call(rounds.size() == 3 and rounds[2]["outcome"] == "failed" and (rounds[2]["inputs"] as Array).is_empty()
		and rounds[2]["active_elapsed_ms"] == 1000, "a timeout sends no input and the full round")
	view.free()

extends RefCounted

## OS-38 AI Battle gameplay: every catalog question validated over 1,000 seeds per mini-game, the Classic scenes
## rendering catalog rounds (one engine), negative validation, and the match screen itself — timer only after the
## question is drawn, exact catalog durations, answers/evidence, feedback, void rounds, exit confirmation and no
## bottom navigation. Local AI tickets only; nothing reaches a server.

const RANKED: String = "res://scenes/ranked.tscn"
const SEEDS: int = 1000
## Scenes mounted per mini-game for the render check (the payload check covers all 1,000).
const MOUNTS: int = 200

var _check: Callable
var _runner: Node
var _view: SubViewport
var _definitions: Dictionary[String, MiniGameDefinition] = {}


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os38-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os38-profile.json"))
	SaveService.store.onboarding_complete = true
	TranslationServer.set_locale("en")
	for definition: MiniGameDefinition in (load("res://data/game_rules.tres") as GameRules).registry.definitions:
		_definitions[str(definition.id)] = definition
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_compatibility()
	_question_payloads()
	_negative_validation()
	await _scene_rendering()
	await _match_flow()
	await _wrong_and_timeout()
	await _void_round()
	await _leave_confirmation()
	_view.queue_free()
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


static func seed_at(index: int) -> String:
	return ("os38:%d" % index).md5_text()


func _frames(count: int) -> void:
	for index: int in count:
		await _runner.get_tree().process_frame


func _compatibility() -> void:
	var problems: Array[String] = []
	for game: Dictionary in RankedCatalog.GAMES:
		var id: String = str(game["id"])
		if not _definitions.has(id):
			problems.append(id + ":no_classic_scene")
		if not RankedCatalog.supports(id, int(game["duration_ms"])):
			problems.append(id + ":duration_below_minimum")
	_check.call(problems.is_empty(), "every catalog game maps to a Classic scene and a supported duration %s" % [problems])
	_check.call(not RankedCatalog.supports("missing_number", 1000) and not RankedCatalog.supports("quick_math", 2000)
		and RankedCatalog.supports("tap_target", 1000) and not RankedCatalog.supports("unknown", 5000),
		"compatibility minimums reject too-short rounds and unknown games")


## 1,000 seeds × 10 rounds: each mini-game appears exactly once per seed, so 1,000 questions per game.
func _question_payloads() -> void:
	var generated: Dictionary[String, int] = {}
	var unique: Dictionary[String, Dictionary] = {}
	var failures: Array[String] = []
	var mismatches: Array[String] = []
	for index: int in range(SEEDS):
		var seed: String = seed_at(index)
		var plan: Dictionary = AiBots.simulate(seed, "normal", RankedCatalog.ROUND_COUNT)
		for round_id: int in range(1, RankedCatalog.ROUND_COUNT + 1):
			var shown: Dictionary = RankedCatalog.present(seed, RankedCatalog.challenge(seed, round_id))
			var id: String = str(shown["microgame_id"])
			generated[id] = generated.get(id, 0) + 1
			if not unique.has(id):
				unique[id] = {}
			unique[id][_signature(shown)] = true
			var problem: String = RankedCatalog.validate(shown)
			if not problem.is_empty():
				failures.append("%s r%d %s %s" % [seed, round_id, id, problem])
			var bot_round: Dictionary = plan["rounds"][round_id - 1]
			if str(bot_round["microgame_id"]) != id or int(bot_round["reaction_ms"]) > int(shown["duration_ms"]):
				mismatches.append("%s r%d" % [seed, round_id])
	for game: Dictionary in RankedCatalog.GAMES:
		var id: String = str(game["id"])
		print("QUESTION_STATS %s generated=%d unique=%d" % [id, generated.get(id, 0), (unique.get(id, {}) as Dictionary).size()])
	_check.call(generated.size() == 10 and generated.values().all(func(count: int) -> bool: return count == SEEDS),
		"1,000 questions generated for each of the 10 mini-games")
	_check.call(failures.is_empty(), "no invalid question in 10,000 (%d failed: %s)" % [failures.size(), failures.slice(0, 5)])
	_check.call(mismatches.is_empty(), "bot plays the same mini-game and duration as the player %s" % [mismatches.slice(0, 5)])


func _signature(shown: Dictionary) -> String:
	var keys: Array[String] = ["expected", "labels", "expression", "sequence", "missing_index", "word_index", "tint",
		"x", "y"]
	var parts: PackedStringArray = []
	for key: String in keys:
		parts.append(str(shown.get(key, "")))
	return "|".join(parts)


func _negative_validation() -> void:
	var seed: String = seed_at(0)
	var by_game: Dictionary[String, Dictionary] = {}
	for round_id: int in range(1, 11):
		var shown: Dictionary = RankedCatalog.present(seed, RankedCatalog.challenge(seed, round_id))
		by_game[str(shown["microgame_id"])] = shown
	var cases: Array[Array] = []
	var missing: Dictionary = by_game["missing_number"].duplicate(true)
	missing.erase("sequence")
	cases.append([missing, "missing_content", "missing sequence"])
	var broken: Dictionary = by_game["missing_number"].duplicate(true)
	broken["sequence"] = [1, 2, 4, 8]
	cases.append([broken, "ambiguous_sequence", "non-arithmetic sequence"])
	var duplicated: Dictionary = by_game["quick_math"].duplicate(true)
	var labels: Array = Array(duplicated["labels"])
	labels[(int(duplicated["expected"]) + 1) % 4] = labels[int(duplicated["expected"])]
	duplicated["labels"] = labels
	cases.append([duplicated, "duplicate_answers", "duplicate options"])
	var absent: Dictionary = by_game["quick_math"].duplicate(true)
	absent["answer"] = int(absent["answer"]) + 100
	cases.append([absent, "missing_correct_answer", "correct answer not among options"])
	var wrong_index: Dictionary = by_game["missing_number"].duplicate(true)
	wrong_index["expected"] = (int(wrong_index["expected"]) + 1) % 4
	cases.append([wrong_index, "missing_correct_answer", "graded index is not the correct option"])
	var short: Dictionary = by_game["quick_math"].duplicate(true)
	short["duration_ms"] = 1000
	cases.append([short, "unsupported_duration", "duration below the game's minimum"])
	var stroop: Dictionary = by_game["color_conflict"].duplicate(true)
	stroop["word_index"] = stroop["expected"]
	cases.append([stroop, "invalid_visual", "colour word equal to its ink"])
	var target: Dictionary = by_game["tap_target"].duplicate(true)
	target["x"] = 990
	cases.append([target, "invalid_visual", "target outside the board"])
	var empty: Dictionary = by_game["odd_shape"].duplicate(true)
	empty["prompt_key"] = ""
	cases.append([empty, "missing_content", "empty instruction"])
	for item: Array in cases:
		var got: String = RankedCatalog.validate(item[0])
		_check.call(got == item[1], "validation rejects %s (%s, got '%s')" % [item[2], item[1], got])


## The Classic scene renders the catalog round: same answer index, visible question, valid challenge.
func _scene_rendering() -> void:
	var host := Control.new()
	host.size = Vector2(1000, 1400)
	_view.add_child(host)
	var problems: Array[String] = []
	var mounted: Dictionary[String, int] = {}
	for index: int in range(SEEDS):
		var seed: String = seed_at(index)
		for round_id: int in range(1, 11):
			var shown: Dictionary = RankedCatalog.present(seed, RankedCatalog.challenge(seed, round_id))
			var id: String = str(shown["microgame_id"])
			if mounted.get(id, 0) >= MOUNTS:
				continue
			mounted[id] = mounted.get(id, 0) + 1
			var round := RoundController.new()
			var context := MiniGameContext.new(_definitions[id], round_id, 1, 0, int(shown["duration_ms"]))
			context.bind_challenge(shown)
			if not round.prepare(context, host):
				problems.append("%s %s prepare" % [seed, id])
				round.dispose()
				continue
			var problem: String = _render_problem(round.mini_game, shown)
			if not problem.is_empty():
				problems.append("%s %s %s" % [seed, id, problem])
			round.dispose()
	await _frames(1)
	host.queue_free()
	_check.call(problems.is_empty(), "Classic scenes render %d catalog rounds per game faithfully %s" % [MOUNTS, problems.slice(0, 5)])


func _render_problem(game: BaseMiniGame, shown: Dictionary) -> String:
	if game.context.duration_ms != int(shown["duration_ms"]):
		return "duration %d" % game.context.duration_ms
	var expected: int = int(shown["expected"])
	if game is ChoiceGrid:
		var grid := game as ChoiceGrid
		if grid.correct_index != expected or grid.cells.size() != 4:
			return "answer index"
		var prompt := grid.find_children("*", "ChallengePrompt", true, false)
		if prompt.is_empty() or (prompt[0] as ChallengePrompt).instruction_text.is_empty():
			return "instruction"
	if game is MissingNumber:
		var sequence := game.find_child("Sequence", true, false) as RichTextLabel
		var labels: PackedStringArray = PackedStringArray(Array(shown["labels"]).map(func(v: Variant) -> String: return str(v)))
		if sequence == null or not sequence.get_parsed_text().contains("?") or sequence.get_parsed_text().split("?").size() != 2:
			return "sequence hidden"
		for index: int in range(4):
			if str((game as MissingNumber).answers[index]) != labels[index]:
				return "options"
	elif game is NumericChallenge:
		var expression := game.find_child("Expression", true, false) as Label
		if expression == null or not expression.text.begins_with(str(shown["expression"])):
			return "expression"
	elif game is ColorConflict:
		var conflict := game as ColorConflict
		if conflict.ink_index != expected or conflict.word_index != int(shown["word_index"]) or conflict.ink_index == conflict.word_index:
			return "stroop"
	elif game is SwipeDirection:
		if (game as SwipeDirection).shown_direction != SwipeDirection.DIRECTIONS[expected]:
			return "direction"
	return ""


func _open(seed: String, difficulty: String = "hard") -> Control:
	var screen := (load(RANKED) as PackedScene).instantiate() as Control
	screen.set("ticket", RankedTicket.local_ai(seed, difficulty))
	_view.add_child(screen)
	await _frames(2)
	return screen


func _phase(screen: Control) -> GameState.Phase:
	return (screen.get("_session") as GameSession).phase


func _wait_playing(screen: Control) -> bool:
	for frame: int in range(240):
		if _phase(screen) == GameState.Phase.PLAYING:
			return true
		await _frames(1)
	return false


func _press(game: Control, local: Vector2) -> InputEventScreenTouch:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = game.get_global_transform_with_canvas() * local
	return touch


func _seed_for(id: String) -> String:
	for index: int in range(5000):
		var candidate: String = seed_at(100000 + index)
		if RankedCatalog.round_order(candidate)[0] == id:
			return candidate
	return ""


func _match_flow() -> void:
	var seed: String = _seed_for("missing_number")
	var screen: Control = await _open(seed)
	_check.call(screen.find_children("*", "ArcadeBottomNavigation", true, false).is_empty(),
		"bottom navigation is hidden during a match")
	_check.call(screen.find_child("ExitButton", true, false) != null and screen.find_child("Leave Match", true, false) == null,
		"small exit icon instead of a full-width Leave Match button")
	var round: RoundController = screen.get("_round")
	var display: CircularTimer = screen.get("_timer")
	_check.call(display.value == 3000 and screen.find_child("QuickHelpSheet", true, false) == null,
		"Match HUD uses the ticket's timer and has no in-round help")
	_check.call(_phase(screen) == GameState.Phase.COUNTDOWN and round.timer.elapsed_usec() == 0,
		"round waits in countdown; the answer timer has not started")
	var game := round.mini_game as MissingNumber
	_check.call(game != null and (game.find_child("Sequence", true, false) as RichTextLabel).get_parsed_text().contains("?"),
		"Missing Number shows its sequence with the gap")
	var started: bool = await _wait_playing(screen)
	_check.call(started and game.is_visible_in_tree() and game.size.y > 0.0, "timer starts only once the question is laid out")
	_check.call(round.timer.duration_usec() == 3000 * 1000, "Missing Number keeps its 3,000 ms catalog duration")
	var expected: int = game.correct_index
	screen.call("_input", _press(game, game.cells[expected].get_center()))
	_check.call(_phase(screen) == GameState.Phase.ROUND_SUCCESS, "tapping the correct answer wins the round")
	var rounds: Array = screen.get("_rounds")
	_check.call(rounds.size() == 1 and int(rounds[0]["inputs"][0]["x"]) == expected and rounds[0]["outcome"] == "success"
		and int(rounds[0]["active_elapsed_ms"]) == int(rounds[0]["inputs"][0]["at_ms"]),
		"evidence uses the catalog encoding (choice index, elapsed ms)")
	var hud: GameplayHUD = screen.get("_hud")
	_check.call(hud.score.text == "1" and hud.combo.get("_number").text == "×1",
		"Match HUD reflects one accepted score and combo")
	var board := screen.find_child("BattleScoreboard", true, false)
	_check.call((board.find_child("Player", true, false).find_child("Score", true, false) as Label).text == "1",
		"player score updates on the scoreboard")
	_check.call((screen.find_child("Status", true, false) as Label).text == "Correct"
		and (screen.find_child("StatusIcon", true, false) as Control).visible, "correct feedback with check icon")
	var dots := screen.find_child("RoundDots", true, false)
	_check.call(dots != null and dots.get_child_count() == 10, "ten round progress indicators")
	screen.free()
	# 2,500 ms games used to be normalized to a 1-second timer.
	screen = await _open(_seed_for("odd_shape"))
	await _wait_playing(screen)
	_check.call((screen.get("_round") as RoundController).timer.duration_usec() == 2500 * 1000,
		"shape rounds run their full 2,500 ms, not a normalized 1 s")
	screen.free()


func _wrong_and_timeout() -> void:
	var screen: Control = await _open(_seed_for("quick_math"))
	await _wait_playing(screen)
	var game := (screen.get("_round") as RoundController).mini_game as NumericChallenge
	var wrong: int = (game.correct_index + 1) % 4
	screen.call("_input", _press(game, game.cells[wrong].get_center()))
	var rounds: Array = screen.get("_rounds")
	_check.call(_phase(screen) == GameState.Phase.ROUND_FAILED and rounds[0]["outcome"] == "failed"
		and int(rounds[0]["inputs"][0]["x"]) == wrong and (screen.get("_outcomes") as Dictionary)[1] == "failed",
		"a wrong answer fails the round with pink feedback")
	screen.free()
	screen = await _open(_seed_for("dont_tap"))
	await _wait_playing(screen)
	var waited: int = 0
	while _phase(screen) == GameState.Phase.PLAYING and waited < 400:
		await _frames(1)
		waited += 1
	_check.call(_phase(screen) == GameState.Phase.ROUND_SUCCESS and (screen.get("_outcomes") as Dictionary)[1] == "success",
		"not tapping on Don't Tap is a success, never a timeout")
	screen.free()
	screen = await _open(_seed_for("tap_target"))
	await _wait_playing(screen)
	waited = 0
	while _phase(screen) == GameState.Phase.PLAYING and waited < 400:
		await _frames(1)
		waited += 1
	rounds = screen.get("_rounds")
	_check.call((screen.get("_outcomes") as Dictionary).get(1, "") == "timeout" and int(rounds[0]["active_elapsed_ms"]) == 2000
		and (rounds[0]["inputs"] as Array).is_empty(), "no answer times out (amber) with the full duration")
	screen.free()


func _void_round() -> void:
	var seed: String = _seed_for("quick_math")
	var screen := (load(RANKED) as PackedScene).instantiate() as Control
	var ticket: RankedTicket = RankedTicket.local_ai(seed, "legendary")
	var tampered: Dictionary = ticket.challenges[0].duplicate(true)
	var labels: Array = Array(tampered["labels"])
	labels[0] = labels[1]
	tampered["labels"] = labels
	ticket.challenges[0] = tampered
	screen.set("ticket", ticket)
	_view.add_child(screen)
	await _frames(2)
	_check.call((screen.get("_outcomes") as Dictionary).get(1, "") == "void" and (screen.get("_rounds") as Array).is_empty()
		and (screen.find_child("Status", true, false) as Label).text == "Round skipped — not counted",
		"an invalid question is never shown and is not a loss or timeout")
	var plan: Dictionary = AiBots.simulate(seed, "legendary", 10)
	var result: Dictionary = screen.call("ai_result")
	var bot_first: int = 1 if bool(plan["rounds"][0]["success"]) else 0
	_check.call(int(result["rounds"]) == 9 and int(result["bot"]["score"]) == int(plan["score"]) - bot_first,
		"a void round counts for neither side")
	screen.free()


func _leave_confirmation() -> void:
	var screen: Control = await _open(_seed_for("color_choice"))
	await _wait_playing(screen)
	screen.call("_ask_leave")
	var dialog := screen.find_child("LeaveConfirm", true, false) as Control
	_check.call(dialog != null and dialog.visible and _phase(screen) == GameState.Phase.PAUSED,
		"exit asks for confirmation and holds the round")
	screen.call("_stay")
	_check.call(not dialog.visible and _phase(screen) == GameState.Phase.PLAYING, "Keep Playing resumes the round")
	var ticket: RankedTicket = screen.get("ticket")
	_check.call(not ticket.begun, "an AI battle never opens a ranked run (no RP)")
	screen.free()

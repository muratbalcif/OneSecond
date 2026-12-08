extends RefCounted

## Match Setup: rules parity with the backend (golden values from backend/src/competitive-runs/catalog.ts),
## client validation of every difficulty × duration, the bottom sheet (defaults, choices, CTA per match type,
## close / back / confirm, layout), the AI flow order (bot -> setup -> start) and rules on duel cards.

const OS37 = preload("res://tests/os37_ai_battle.gd")
const AI_BATTLE: String = "res://scenes/ai_battle.tscn"
const SEED: String = "0123456789abcdef0123456789abcdef"
const SIZES: Array[Vector2i] = [Vector2i(1080, 1920), Vector2i(1080, 2400), Vector2i(1170, 2532)]
## node -e with backend dist: matchRound(SEED, 1..10, rules) and simulateBot(SEED, "normal", 10, -, matchGames, ms).
const GOLDEN: Array[Dictionary] = [
	{"rules": ["hard", 2000], "games": ["color_conflict", "tap_target", "odd_shape", "dont_tap", "swipe_direction",
		"color_conflict", "tap_target", "odd_shape", "dont_tap", "swipe_direction"],
		"last_digest": "cf98c8323d12e2db97ab83fd2dbbbacd7712a8792d586a9100e6d0f78132b97f", "bot": [7, 654]},
	{"rules": ["expert", 1000], "games": ["tap_target", "dont_tap", "tap_target", "dont_tap", "tap_target", "dont_tap",
		"tap_target", "dont_tap", "tap_target", "dont_tap"],
		"last_digest": "e4d9e52b186c91e11001edc6c1e70d0936e64b8aa125b45602b79b52f3797d8e", "bot": [7, 583]},
	{"rules": ["easy", 5000], "games": ["tap_target", "dont_tap", "largest_shape", "color_choice", "swipe_direction",
		"smallest_shape", "tap_target", "dont_tap", "largest_shape", "color_choice"],
		"last_digest": "471ac7da36387e2aa1de93ca03c531487dde9ca9540277fb60a6d252cbc5b0b6", "bot": [7, 589]},
]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	var saved_locale: String = TranslationServer.get_locale()
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_parity()
	_validation()
	await _sheet()
	await _layout()
	await _ai_flow()
	await _duel_card_rules()
	_localization()
	_view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player
	TranslationServer.set_locale(saved_locale)


func _frames(count: int) -> void:
	for index: int in count:
		await _runner.get_tree().process_frame


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.add_child(host)
	return host


func _parity() -> void:
	for golden: Dictionary in GOLDEN:
		var rules: Dictionary = MatchRules.make(str(golden["rules"][0]), int(golden["rules"][1]))
		var rounds: Array[Dictionary] = MatchRules.challenges(SEED, rules)
		var ids: Array = rounds.map(func(row: Dictionary) -> String: return str(row["microgame_id"]))
		var timed: bool = rounds.all(func(row: Dictionary) -> bool: return int(row["duration_ms"]) == int(rules["round_duration_ms"]))
		_check.call(ids == golden["games"] and str(rounds[9]["challenge_digest"]) == golden["last_digest"] and timed,
			"%s %d ms: same games, digests and round time as the server" % golden["rules"])
		var bot: Dictionary = AiBots.simulate(SEED, "normal", 10, MatchRules.games(rules), int(rules["round_duration_ms"]))
		_check.call(int(bot["score"]) == int(golden["bot"][0]) and int(bot["average_reaction_ms"]) == int(golden["bot"][1]),
			"%s %d ms: AI fallback bot matches the server simulation" % golden["rules"])
	var legacy := RankedTicket.local_ai(SEED, "hard")
	_check.call(legacy.rules.is_empty() and legacy.challenges[0] == RankedCatalog.challenge(SEED, 1),
		"without match setup the AI battle keeps legacy catalog rounds")


func _validation() -> void:
	var problems: Array[String] = []
	for difficulty: String in MatchRules.DIFFICULTIES:
		for duration: int in MatchRules.DURATIONS_MS:
			for round: Dictionary in MatchRules.challenges(SEED, MatchRules.make(difficulty, duration)):
				var problem: String = RankedCatalog.validate(RankedCatalog.present(SEED, round))
				if not problem.is_empty():
					problems.append("%s:%d:%s:%s" % [difficulty, duration, round["microgame_id"], problem])
	_check.call(problems.is_empty(), "every difficulty × duration round renders and validates on the client %s" % [problems])
	_check.call(MatchRules.parse({"difficulty": "insane", "round_duration_ms": 3000}).is_empty()
		and MatchRules.parse({"difficulty": "hard", "round_duration_ms": 2500}).is_empty()
		and MatchRules.parse(null).is_empty()
		and MatchRules.parse({"difficulty": "hard", "round_duration_ms": 2000}) == MatchRules.make("hard", 2000),
		"server rules parse strictly; anything else is a legacy match")


func _sheet() -> void:
	var host := _host()
	var sheet := MatchSetupSheet.present(host, MatchSetupSheet.Kind.QUICK_MATCH)
	await _frames(4)
	var difficulty := sheet.find_child("Difficulty", true, false) as GridContainer
	var duration := sheet.find_child("Duration", true, false) as HBoxContainer
	_check.call(sheet.rules == MatchRules.make() and (sheet.find_child("normal", true, false) as Button).button_pressed
		and (sheet.find_child("d3000", true, false) as Button).button_pressed, "defaults: Normal, 3 seconds, 10 rounds")
	_check.call(difficulty.columns == 2 and difficulty.get_child_count() == 4 and duration.get_child_count() == 5,
		"difficulty is a 2×2 grid and duration a single row of five")
	_check.call((sheet.find_child("Title", true, false) as Label).text == "MATCH_SETUP_QUICK_TITLE"
		and (sheet.find_child("Confirm", true, false) as Button).text == "MATCH_SETUP_FIND"
		and sheet.find_child("Handle", true, false) != null and sheet.find_child("Close", true, false) != null,
		"quick match: title, drag handle, close and Find Opponent")
	var chosen: Array[Dictionary] = []
	sheet.confirmed.connect(func(rules: Dictionary) -> void: chosen.append(rules))
	(sheet.find_child("hard", true, false) as Button).pressed.emit()
	(sheet.find_child("d2000", true, false) as Button).pressed.emit()
	_check.call((sheet.find_child("Summary", true, false) as Label).text == "Hard · 2 s · 10 rounds"
		and not (sheet.find_child("normal", true, false) as Button).button_pressed, "compact summary follows the choice")
	(sheet.find_child("Confirm", true, false) as Button).pressed.emit()
	await _frames(20)
	_check.call(chosen == [MatchRules.make("hard", 2000)] and not is_instance_valid(sheet), "confirm emits the rules once and closes")
	var again := MatchSetupSheet.present(host, MatchSetupSheet.Kind.DUEL, "Ayşe")
	await _frames(4)
	_check.call(again.rules == MatchRules.make("hard", 2000)
		and (again.find_child("Confirm", true, false) as Button).text == "MATCH_SETUP_INVITE"
		and (again.find_child("Context", true, false) as Label).text == "Ayşe",
		"duel sheet remembers the last choice, names the friend and sends an invitation")
	var closed: Array[bool] = []
	again.closed.connect(func() -> void: closed.append(true))
	again.confirmed.connect(func(_rules: Dictionary) -> void: closed.append(false))
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	_view.push_input(back)
	await _frames(20)
	_check.call(closed == [true] and not is_instance_valid(again), "back closes the sheet without starting anything")
	var ai := MatchSetupSheet.present(host, MatchSetupSheet.Kind.AI_BATTLE)
	await _frames(2)
	_check.call((ai.find_child("Confirm", true, false) as Button).text == "MATCH_SETUP_START", "AI sheet starts the match")
	ai.close()
	await _frames(20)
	host.queue_free()


func _layout() -> void:
	for size: Vector2i in SIZES:
		_view.size = size
		var host := _host()
		var sheet := MatchSetupSheet.present(host, MatchSetupSheet.Kind.QUICK_MATCH, "Pixel Bot")
		await _frames(30)
		var panel := sheet.find_child("Sheet", true, false) as Control
		var targets: Array[Node] = sheet.find_children("*", "Button", true, false)
		var small: Array[String] = []
		for item: Node in targets:
			var button := item as Button
			if button.size.y < ArenaPremiumTheme.px(44.0) or button.size.x < ArenaPremiumTheme.px(44.0):
				small.append(button.name)
		var rect := Rect2(Vector2.ZERO, Vector2(size))
		_check.call(rect.encloses(panel.get_global_rect().grow(-1.0)) and small.is_empty(),
			"%dx%d: the sheet fits on screen and every touch target is large %s %s" % [size.x, size.y, small, panel.get_global_rect()])
		host.queue_free()
		await _frames(2)
	_view.size = Vector2i(1080, 2337)


func _ai_flow() -> void:
	OnlineService.features = {"FEATURE_AI_BATTLE": true, "FEATURE_ONLINE_AUTH": true}
	OnlineService.player = {"id": "test-player", "username": "tester"}
	var fake := OS37.FakeApi.new()
	var screen := (load(AI_BATTLE) as PackedScene).instantiate() as Control
	screen.set("api", fake.call_api)
	_view.add_child(screen)
	await _frames(6)
	screen.call("select", "hard")
	screen.call("start_battle")
	await _frames(6)
	var sheet := screen.find_child("*", true, false) as Node
	sheet = null
	for child: Node in screen.get_children():
		if child is MatchSetupSheet:
			sheet = child
	_check.call(sheet != null and fake.calls.is_empty() and (sheet.find_child("Context", true, false) as Label).text == AiBattleUi.bot_name("hard"),
		"select bot -> match setup opens first, naming the bot; nothing is sent yet")
	(sheet as MatchSetupSheet).close()
	await _frames(20)
	_check.call(fake.calls.is_empty() and not bool(screen.get("_starting")), "closing the sheet starts nothing")
	screen.queue_free()
	fake.session = {"id": "11111111-1111-4111-8111-111111111111", "kind": "BOT", "seed": SEED,
		"opponent": {"kind": "BOT", "difficulty": "hard", "is_bot": true},
		"rules": {"difficulty": "expert", "round_duration_ms": 1000, "rounds": 10}}
	var ticket: RankedTicket = await AiBattleUi.open_battle("hard", fake.call_api, MatchRules.make("expert", 1000))
	_check.call(fake.bodies[0].get("rules") == MatchRules.make("expert", 1000) and ticket.rules == MatchRules.make("expert", 1000)
		and ticket.challenges == MatchRules.challenges(SEED, ticket.rules) and ticket.round_duration(3) == 1000,
		"AI battle sends the rules and plays the server's locked rules")


func _duel_card_rules() -> void:
	var data := {"run_id": "11111111-1111-4111-8111-111111111111", "seed": SEED, "ticket": "a".repeat(64),
		"ruleset_version": RankedCatalog.VERSION, "generator_version": RankedCatalog.VERSION,
		"issued_at": "2026-12-08T10:00:00Z", "expires_at": "2026-12-08T10:30:00Z",
		"config": {"mode_id": "duel", "duration_ms": 3000, "capability_partition": "one_handed", "assistance_partition": "standard"},
		"match_rules": {"difficulty": "easy", "round_duration_ms": 5000, "rounds": 10},
		"rounds": MatchRules.challenges(SEED, MatchRules.make("easy", 5000))}
	var ticket := RankedTicket.parse(data)
	_check.call(ticket != null and ticket.rules == MatchRules.make("easy", 5000) and ticket.round_duration(1) == 5000,
		"duel run tickets carry the locked rules and the server round time")


func _localization() -> void:
	var keys: Array[String] = ["MATCH_SETUP_QUICK_TITLE", "MATCH_SETUP_AI_TITLE", "MATCH_SETUP_DUEL_TITLE", "MATCH_SETUP_FIND",
		"MATCH_SETUP_START", "MATCH_SETUP_INVITE", "MATCH_SETUP_DIFFICULTY", "MATCH_SETUP_DURATION", "MATCH_SETUP_SECONDS",
		"MATCH_SETUP_SUMMARY", "MATCH_DIFFICULTY_EASY", "MATCH_DIFFICULTY_NORMAL", "MATCH_DIFFICULTY_HARD",
		"MATCH_DIFFICULTY_EXPERT", "INVALID_MATCH_RULES"]
	var missing: Array[String] = []
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				missing.append(locale + ":" + key)
	TranslationServer.set_locale("tr")
	var turkish: String = MatchRules.summary(MatchRules.make("expert", 4000))
	TranslationServer.set_locale("en")
	_check.call(missing.is_empty() and turkish == "Uzman · 4 sn · 10 tur", "EN/TR match setup text %s" % [missing])

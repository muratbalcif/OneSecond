extends RefCounted

## OS-37 Smart Matchmaking & AI Battle: bot engine parity with the backend (golden values), five
## difficulties, adaptive pick, tie rules, separate versioned stats with capped / deduplicated XP, offline
## battles, the battle HUD, the result screen, every matchmaking state through a fake API (searching,
## timeout, keep searching, cancel, cancel-vs-match race, AI fallback, real match, expiry, offline),
## Arena entries, EN/TR and layout. Screens use their `api` seam; nothing reaches a server.

const AI_BATTLE: String = "res://scenes/ai_battle.tscn"
const MATCHMAKING: String = "res://scenes/matchmaking.tscn"
const RESULT: String = "res://scenes/ai_battle_result.tscn"
const RANKED: String = "res://scenes/ranked.tscn"
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932)]
const SEED: String = "0123456789abcdef0123456789abcdef"
const PLAYER: Dictionary = {"id": "test-player", "username": "tester", "displayName": "Tester", "accountState": "linked"}
const FLAGS: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_QUICK_MATCH", "FEATURE_AI_BATTLE",
	"FEATURE_AI_MATCHMAKING_FALLBACK", "FEATURE_AI_ADAPTIVE_DIFFICULTY", "FEATURE_DUELS"]

var _check: Callable
var _runner: Node
var _view: SubViewport
var _directory: String


## Scripted matchmaking server. `tickets` holds the reply for each poll in order; the last one repeats.
class FakeApi:
	var calls: Array[String] = []
	var bodies: Array[Dictionary] = []
	var tickets: Array[Dictionary] = []
	var cancel_reply: Dictionary = {}
	var session: Dictionary = {}
	var complete_reply: Dictionary = {}
	var fail_all: String = ""

	func call_api(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, payload: Dictionary = {},
			_authenticated: bool = true) -> OnlineHttp.Reply:
		calls.append(("POST " if method == HTTPClient.METHOD_POST else "GET ") + path)
		bodies.append(payload)
		var reply := OnlineHttp.Reply.new()
		if not fail_all.is_empty():
			reply.code = fail_all
			return reply
		reply.status = 200
		reply.code = ""
		if path == "/matchmaking/active":
			reply.data = {"ticket": null, "session": null}
		elif path == "/matchmaking/tickets" or (path.begins_with("/matchmaking/tickets/") and method == HTTPClient.METHOD_GET):
			reply.data = tickets[0] if tickets.size() == 1 else tickets.pop_front()
		elif path.ends_with("/cancel"):
			reply.data = cancel_reply
		elif path.ends_with("/keep-searching"):
			reply.data = {"id": "t1", "state": "SEARCHING", "elapsed_ms": 16000, "fallback_offered": false}
		elif path.ends_with("/play-ai"):
			reply.data = {"id": "t1", "state": "AI_FALLBACK", "session_id": session.get("id", ""), "elapsed_ms": 16000}
		elif path == "/matchmaking/ai-sessions":
			reply.data = session
		elif path.ends_with("/start"):
			reply.data = {"session": session, "run": {"run_id": "run"} if session.get("kind") == "REAL" else null}
		elif path.ends_with("/complete"):
			reply.data = complete_reply
		elif path.begins_with("/matchmaking/sessions/"):
			reply.data = session
		else:
			reply.status = 404
			reply.code = "NOT_FOUND"
		return reply

	func count(prefix: String) -> int:
		return calls.filter(func(path: String) -> bool: return path.begins_with(prefix)).size()


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	_directory = directory
	var saved_store: SaveStore = SaveService.store
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_base: Variant = OnlineService.get("_base")
	var saved_state: int = OnlineService.state
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os37-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os37-profile.json"))
	SaveService.store.onboarding_complete = true
	TranslationServer.set_locale("en")
	_offline()
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_engine()
	_store()
	_ticket()
	_localization()
	await _ai_screen()
	await _open_battle()
	await _battle_hud()
	await _result()
	await _matchmaking()
	await _hub()
	await _layout()
	_view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player
	OnlineService.set("_base", saved_base)
	OnlineService.state = saved_state
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


func _online(flags: Array[String] = FLAGS) -> void:
	OnlineService.set("_base", "https://tests.invalid")
	OnlineService.features = {}
	for flag: String in flags:
		OnlineService.features[flag] = true
	OnlineService.player = PLAYER.duplicate()
	OnlineService.state = OnlineService.State.ONLINE


func _offline() -> void:
	OnlineService.set("_base", "")
	OnlineService.features = {}
	OnlineService.player = {}
	OnlineService.state = OnlineService.State.OFFLINE


func _fresh_store(file: String) -> AiBattleStore:
	DirAccess.remove_absolute(_directory.path_join(file))
	return AiBattleStore.new(_directory.path_join(file))


func _frames(count: int) -> void:
	for index: int in count:
		await _runner.get_tree().process_frame


func _open(path: String, setup: Callable = Callable()) -> Control:
	var screen := (load(path) as PackedScene).instantiate() as Control
	if setup.is_valid():
		setup.call(screen)
	_view.add_child(screen)
	await _frames(6)
	return screen


func _text(root: Node, node_name: String) -> String:
	var label := root.find_child(node_name, true, false) as Label if root != null else null
	return label.text if label != null else ""


# ---------------------------------------------------------------------------------------------------------

func _engine() -> void:
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.AI_BATTLE_ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 16:
			missing.append(id)
	_check.call(missing.is_empty(), "every OS-37 illustration loads %s" % [missing])
	var arts: Dictionary = {}
	for difficulty: String in AiBots.DIFFICULTIES:
		arts[FileAccess.get_file_as_string("res://assets/ai_battle/%s.svg" % AiBattleUi.ART[difficulty]).md5_text()] = true
	_check.call(arts.size() == 5, "each bot has its own character art, not a shared recolour")
	_check.call(AiBots.validate().is_empty(), "every bot fits every catalog time limit %s" % [AiBots.validate()])
	var names: Array = AiBots.DIFFICULTIES.map(func(d: String) -> String: return AiBots.profile(d)["name"])
	_check.call(names == ["Pixel Bot", "Nova Bot", "Cyber Bot", "Phantom AI", "Omega AI"]
		and AiBattleUi.reaction_text("easy") == "650 – 1,200 ms" and AiBattleUi.accuracy_text("easy") == "55 – 70%"
		and AiBattleUi.reaction_text("legendary") == "130 – 320 ms" and AiBattleUi.accuracy_text("legendary") == "95 – 99%"
		and AiBattleUi.color("expert") == Color("#FCD34D"), "bot table matches the spec")
	# Same values as backend/test/matchmaking.test.cjs: GDScript and TypeScript engines agree exactly.
	_check.call(is_equal_approx(AiBots.unit(SEED, "easy", 1, 1), 0.6813822176773101), "seeded unit matches the server")
	var golden: Dictionary = {"easy": [9, 950], "normal": [7, 629], "hard": [9, 366], "expert": [10, 339],
		"legendary": [9, 226]}
	var parity: bool = true
	for difficulty: String in golden:
		var plan: Dictionary = AiBots.simulate(SEED, difficulty)
		parity = parity and int(plan["score"]) == golden[difficulty][0] \
			and int(plan["average_reaction_ms"]) == golden[difficulty][1] and plan == AiBots.simulate(SEED, difficulty)
	_check.call(parity, "all five difficulties replay the server's bot match exactly (golden values)")
	var means: Array[float] = []
	var varied: bool = true
	var in_window: bool = true
	for difficulty: String in AiBots.DIFFICULTIES:
		var total: int = 0
		var scores: Dictionary = {}
		for index: int in 120:
			var plan: Dictionary = AiBots.simulate("%032x" % index, difficulty)
			total += int(plan["score"])
			scores[int(plan["score"])] = true
			for row: Dictionary in plan["rounds"]:
				var limit: int = int(RankedCatalog.contract(str(row["microgame_id"]))["duration_ms"])
				in_window = in_window and int(row["reaction_ms"]) <= limit and int(row["reaction_ms"]) >= 80
		varied = varied and scores.size() > 1 and not scores.has(-1)
		means.append(total / 120.0)
	_check.call(varied and in_window, "no bot always wins or always loses, and reactions stay in each window")
	_check.call(means[0] < means[1] and means[1] < means[2] and means[2] < means[3] and means[3] < means[4],
		"harder bots score higher on average %s" % [means])
	_check.call(AiBots.adaptive(0, -1.0, -1.0, []) == "normal" and AiBots.adaptive(1, 950.0, 0.5, []) == "easy"
		and AiBots.adaptive(40, 300.0, 0.98, [], 2200) == "legendary"
		and AiBots.DIFFICULTIES.find(AiBots.adaptive(12, 650.0, 0.75, ["WIN", "WIN", "WIN"]))
			== AiBots.DIFFICULTIES.find(AiBots.adaptive(12, 650.0, 0.75, [])) + 1,
		"adaptive difficulty follows level, reaction, success rate, RP and recent results")
	var a: Dictionary = {"score": 7, "correct": 7, "timeouts": 0, "average_reaction_ms": 500}
	_check.call(AiBots.outcome(a, {"score": 6, "correct": 6, "timeouts": 0, "average_reaction_ms": 300}) == "WIN"
		and AiBots.outcome(a, {"score": 7, "correct": 7, "timeouts": 1, "average_reaction_ms": 300}) == "WIN"
		and AiBots.outcome(a, {"score": 7, "correct": 7, "timeouts": 0, "average_reaction_ms": 450}) == "LOSS"
		and AiBots.outcome(a, a.duplicate()) == "DRAW", "duel tie rules: score, correct, timeouts, reaction")


func _store() -> void:
	var store := _fresh_store("os37-ai.json")
	var today: String = "2026-12-05"
	var first: int = store.record("b1", "hard", "WIN", today)
	var replay: int = store.record("b1", "hard", "WIN", today)
	_check.call(first == 30 and replay == 0 and int(store.data["played"]) == 1 and store.highest_defeated() == "hard",
		"a battle is counted once; a replay grants no XP")
	var total: int = first
	for index: int in 10:
		total += store.record("c%d" % index, "easy", "WIN", today)
	_check.call(total == AiBots.XP_DAILY_CAP and int(store.data["xp_today"]) == AiBots.XP_DAILY_CAP
		and store.highest_defeated() == "hard", "AI XP is capped per day; highest defeated keeps the hardest")
	_check.call(store.record("next", "normal", "LOSS", "2026-12-06") == 10, "the cap resets the next UTC day")
	_check.call(store.record("server", "normal", "DRAW", "2026-12-06", 0) == 0, "server-decided XP is used as is")
	_check.call(is_equal_approx(store.win_rate(), 11.0 * 100.0 / 13.0) and int(store.data["losses"]) == 1
		and int(store.data["draws"]) == 1, "AI stats keep battles, wins, losses, draws and win rate")
	var reloaded := AiBattleStore.new(_directory.path_join("os37-ai.json"))
	_check.call(int(reloaded.data["played"]) == 13 and int(reloaded.data["version"]) == AiBattleStore.VERSION,
		"AI stats persist with an explicit schema version")
	var legacy := FileAccess.open(_directory.path_join("os37-legacy.json"), FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"played": 4.0, "wins": 2.0, "unknown": true}))
	legacy.close()
	var migrated := AiBattleStore.new(_directory.path_join("os37-legacy.json"))
	_check.call(int(migrated.data["played"]) == 4 and int(migrated.data["version"]) == AiBattleStore.VERSION and not migrated.data.has("unknown"),
		"an unversioned file migrates to the current schema")
	var future := FileAccess.open(_directory.path_join("os37-future.json"), FileAccess.WRITE)
	future.store_string(JSON.stringify({"version": 99, "played": 7}))
	future.close()
	var newer := AiBattleStore.new(_directory.path_join("os37-future.json"))
	_check.call(not newer.writable and not newer.save() and newer.record("x", "easy", "WIN", today) >= 0
		and FileAccess.get_file_as_string(_directory.path_join("os37-future.json")).contains("99"),
		"a newer schema is never overwritten")
	var profile_before: String = JSON.stringify(SaveService.store.progression_payload())
	store.record("isolation", "legendary", "WIN", today)
	_check.call(JSON.stringify(SaveService.store.progression_payload()) == profile_before,
		"AI results do not touch the player profile, ranked or leaderboard data")


func _ticket() -> void:
	var ticket: RankedTicket = RankedTicket.local_ai(SEED, "expert")
	var same: bool = ticket != null and ticket.challenges.size() == 10
	for round_id: int in range(1, 11):
		same = same and ticket.challenge_for(round_id) == RankedCatalog.challenge(SEED, round_id) \
			and ticket.round_duration(round_id) == int(RankedCatalog.challenge(SEED, round_id)["duration_ms"])
	_check.call(same and ticket.uses_catalog() and ticket.uses_fixed_round_count() and ticket.is_ai_battle()
		and ticket.session_id.is_empty(), "AI battle runs the same 10-round catalog sequence and timing as duels")
	_check.call(RankedTicket.local_ai("nothex", "easy") == null and RankedTicket.local_ai(SEED, "boss") == null,
		"invalid seed or difficulty never starts a battle")
	_check.call(RankedTicket.parse({"config": {"mode_id": "ai_battle"}, "ruleset_version": 2, "generator_version": 2}) == null,
		"a server ticket can never be an AI battle (no signed AI runs)")


func _localization() -> void:
	var keys: Dictionary = {}
	var pattern := RegEx.new()
	pattern.compile("\"(OS37_[A-Z0-9_]+)\"")
	for path: String in ["res://ui/competition/ai_battle_screen.gd", "res://ui/competition/ai_battle_ui.gd",
			"res://ui/competition/ai_battle_result_screen.gd", "res://ui/competition/matchmaking_screen.gd",
			"res://ui/competition/competition_hub_screen.gd", "res://ui/online/ranked_screen.gd"]:
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(path)):
			keys[found.get_string(1)] = true
	for difficulty: String in AiBots.DIFFICULTIES:
		keys[AiBattleUi.difficulty_key(difficulty)] = true
	keys.erase("OS37_DIFF_")
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var untranslated: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				untranslated.append(key)
		_check.call(untranslated.is_empty() and keys.size() >= 50, "%s translates all %d OS-37 strings %s"
			% [language, keys.size(), untranslated])
	TranslationServer.set_locale("tr")
	_check.call(TranslationServer.translate("OS37_SELECT_DIFFICULTY") == "ZORLUK SEÇ"
		and TranslationServer.translate("OS37_DIFF_LEGENDARY") == "Efsanevi"
		and TranslationServer.translate("OS37_ROUND_OF") % [4, 10] == "Tur 4 / 10", "Turkish copy reads naturally")
	TranslationServer.set_locale("en")


func _ai_screen() -> void:
	var store := _fresh_store("os37-screen.json")
	var screen: Control = await _open(AI_BATTLE, func(s: Control) -> void: s.set("store", store))
	var rows: Array = AiBots.DIFFICULTIES.map(func(d: String) -> Node: return screen.find_child("Difficulty_" + d, true, false))
	_check.call(not rows.has(null) and _text(rows[0], "DifficultyName") == "OS37_DIFF_EASY"
		and _text(rows[0], "BotName") == "Pixel Bot" and _text(rows[0], "ReactionRange") == "650 – 1,200 ms"
		and _text(rows[4], "AccuracyRange") == "95 – 99%", "five difficulty rows show their bot, art and real ranges")
	_check.call(screen.find_child("Hero", true, false) != null and screen.find_child("Facts", true, false).get_child_count() == 3
		and screen.find_child("StartBattle", true, false) != null and _text(screen, "SectionTitle") == "OS37_SELECT_DIFFICULTY",
		"hero, three info pills, section title and Start Battle are present")
	var chosen: String = str(screen.get("selected"))
	var visible_checks: Array = rows.filter(func(row: Node) -> bool:
		return (row.find_child("Check", true, false) as Control).modulate.a > 0.5)
	_check.call(visible_checks.size() == 1 and visible_checks[0].name == "Difficulty_" + chosen,
		"exactly the selected (recommended) row shows the check")
	(rows[3] as GradientCard).pressed.emit()
	await _frames(1)
	var lit: Array = rows.filter(func(row: Node) -> bool:
		return (row.find_child("Check", true, false) as Control).modulate.a > 0.5)
	_check.call(screen.get("selected") == "expert" and lit.size() == 1 and lit[0] == rows[3], "tapping a row selects it")
	_check.call(screen.find_child("Back", true, false) != null and screen.get("_navigation") != null
		and (screen.get("_navigation") as ArcadeBottomNavigation).active_destination == 1,
		"back button and shared navigation with Competition active")
	screen.free()
	store.data["server_flag"] = false
	_online(["FEATURE_ONLINE_AUTH"])
	OnlineService.features["FEATURE_AI_BATTLE"] = false
	screen = await _open(AI_BATTLE, func(s: Control) -> void: s.set("store", store))
	_check.call(screen.find_child("Unavailable", true, false) != null and screen.find_child("StartBattle", true, false) == null,
		"server flag off hides the battle (off by default in production)")
	screen.free()
	_offline()


func _open_battle() -> void:
	var fake := FakeApi.new()
	var offline: RankedTicket = await AiBattleUi.open_battle("hard", fake.call_api)
	_check.call(offline != null and offline.is_ai_battle() and offline.session_id.is_empty() and fake.calls.is_empty(),
		"offline AI battle uses the local engine and sends nothing")
	_online()
	fake.session = {"id": "11111111-1111-4111-8111-111111111111", "kind": "BOT", "seed": SEED,
		"opponent": {"kind": "BOT", "difficulty": "hard", "is_bot": true}}
	var online: RankedTicket = await AiBattleUi.open_battle("hard", fake.call_api)
	_check.call(online != null and online.seed == SEED and online.session_id == str(fake.session["id"])
		and fake.count("POST /matchmaking/ai-sessions") == 1 and fake.count("POST /matchmaking/sessions/") == 1
		and str(fake.bodies[0].get("idempotency_key", "")).length() >= 8, "online AI battle opens an idempotent server session")
	fake.fail_all = "NETWORK_ERROR"
	var fallback: RankedTicket = await AiBattleUi.open_battle("easy", fake.call_api)
	_check.call(fallback != null and fallback.session_id.is_empty(), "a network failure falls back to an offline battle")
	_offline()


func _battle_hud() -> void:
	var ticket: RankedTicket = RankedTicket.local_ai(SEED, "legendary")
	var screen: Control = await _open(RANKED, func(s: Control) -> void: s.set("ticket", ticket))
	var board := screen.find_child("BattleScoreboard", true, false)
	_check.call(board != null and board.find_child("AiTag", true, false) != null
		and _text(board.find_child("Bot", true, false), "Name") == "Omega AI"
		and _text(board, "RoundLabel") == "Round 1 / 10" and _text(board, "Versus") == "OS37_VS",
		"battle top panel: player, VS with round, bot with AI tag")
	_check.call(not ticket.begun, "an AI battle never opens a ranked run")
	var result: Dictionary = screen.call("ai_result")
	_check.call(result["difficulty"] == "legendary" and int(result["bot"]["score"]) == 9 and int(result["player"]["score"]) == 0
		and result["outcome"] == "LOSS" and not result["bot"].has("rounds"), "battle summary carries both sides")
	screen.free()


func _result() -> void:
	var store := _fresh_store("os37-result.json")
	var data: Dictionary = {"battle_id": "ai-local-1", "session_id": "", "difficulty": "normal", "rounds": 10,
		"outcome": "WIN", "player": {"score": 8, "correct": 8, "incorrect": 2, "timeouts": 0, "average_reaction_ms": 512},
		"bot": {"score": 7, "correct": 7, "incorrect": 3, "timeouts": 0, "average_reaction_ms": 640}}
	var screen: Control = await _open(RESULT, func(s: Control) -> void:
		s.set("store", store)
		s.set("result", data))
	_check.call(_text(screen, "Outcome") == "OS37_VICTORY" and screen.find_child("AiTag", true, false) != null
		and _text(screen.find_child("BotSide", true, false), "Name") == "Nova Bot"
		and _text(screen, "EarnedXp") == "+30 XP earned" and screen.find_child("NotRanked", true, false) != null,
		"result: outcome, both avatars, bot clearly marked, XP and not-ranked note")
	var grid := screen.find_child("Grid", true, false)
	_check.call(grid != null and grid.get_child_count() == 12 and (grid.get_child(4) as Label).text == "80%"
		and (grid.get_child(7) as Label).text == "512 ms" and (grid.get_child(11) as Label).text == "7/10",
		"comparative score, accuracy, average reaction and successful rounds")
	_check.call(screen.find_child("Rematch", true, false) != null and screen.find_child("FindNewOpponent", true, false) != null
		and screen.find_child("BackToArena", true, false) != null, "Rematch, Find New Opponent and Back to Arena")
	screen.free()
	screen = await _open(RESULT, func(s: Control) -> void:
		s.set("store", store)
		s.set("result", data))
	_check.call(_text(screen, "EarnedXp") == "+0 XP earned" and int(store.data["played"]) == 1,
		"reopening the same result grants nothing twice")
	screen.free()
	_online()
	var fake := FakeApi.new()
	fake.complete_reply = {"outcome": "WIN", "xp_awarded": 0, "replayed": true}
	var online: Dictionary = data.duplicate(true)
	online["battle_id"] = "22222222-2222-4222-8222-222222222222"
	online["session_id"] = online["battle_id"]
	screen = await _open(RESULT, func(s: Control) -> void:
		s.set("store", store)
		s.set("api", fake.call_api)
		s.set("result", online))
	await _frames(2)
	_check.call(fake.count("POST /matchmaking/sessions/%s/complete" % online["session_id"]) == 1
		and _text(screen, "EarnedXp") == "+0 XP earned" and not fake.bodies[0].has("seed"),
		"online result: the server's idempotent, capped XP decides")
	screen.free()
	_offline()


func _mm(fake: FakeApi, routes: Array) -> Control:
	return await _open(MATCHMAKING, func(s: Control) -> void:
		s.set("api", fake.call_api)
		s.set("auto_poll", false)
		var store := _fresh_store("os37-mm.json")
		store.data["auto_fallback"] = false
		s.set("store", store)
		s.set("navigate", func(route: Callable) -> void: routes.append(str(route.get_method()))))


func _matchmaking() -> void:
	var routes: Array = []
	var fake := FakeApi.new()
	var screen: Control = await _mm(fake, routes)
	_check.call(screen.get("view") == &"offline" and screen.find_child("PlayAiBattle", true, false) != null
		and fake.calls.is_empty(), "Quick Match without network suggests AI Battle and sends nothing")
	screen.free()
	_online()
	fake = FakeApi.new()
	fake.tickets = [{"id": "t1", "state": "SEARCHING", "elapsed_ms": 3000, "fallback_offered": false}]
	screen = await _mm(fake, routes)
	_check.call(screen.get("view") == &"searching" and _text(screen, "StateTitle") == "OS37_FINDING_OPPONENT"
		and screen.find_child("Placeholder", true, false) != null and screen.find_child("VsLabel", true, false) != null
		and screen.find_child("CancelSearch", true, false) != null and screen.find_child("PlayAi", true, false) != null
		and _text(screen, "Elapsed").begins_with("0:0"), "searching: avatar, animated VS, placeholder, timer, cancel, play AI")
	_check.call(fake.count("POST /matchmaking/tickets") == 1 and str(fake.bodies[1].get("idempotency_key", "")).length() >= 8
		and screen.find_child("SearchingCard", true, false).find_children("*", "Label", true, false).all(
			func(item: Label) -> bool: return item.name in ["Elapsed", "MatchRules"] or not RegEx.create_from_string("\\d").search(TranslationServer.translate(item.text)))
		and fake.bodies[1].get("rules") == MatchRules.make(),
		"one idempotent ticket with the match setup, and no fake player counts")
	screen.call("apply_ticket", {"id": "t1", "state": "SEARCHING", "elapsed_ms": 15200, "fallback_offered": true})
	await _frames(1)
	_check.call(screen.get("view") == &"timeout" and _text(screen, "StateTitle") == "OS37_NO_OPPONENT"
		and screen.find_child("PlayAi", true, false) != null and screen.find_child("KeepSearching", true, false) != null,
		"timeout: No opponent found, Play against AI, Keep searching")
	await screen.call("keep_searching")
	_check.call(screen.get("view") == &"searching" and fake.count("POST /matchmaking/tickets/t1/keep-searching") == 1,
		"keep searching returns to the search")
	fake.session = {"id": "s1", "kind": "BOT", "seed": SEED, "opponent": {"kind": "BOT", "difficulty": "hard", "is_bot": true}}
	await screen.call("play_ai")
	await _frames(2)
	_check.call(fake.count("POST /matchmaking/tickets/t1/play-ai") == 1 and routes.has("ai_match"),
		"Play against AI starts the server's bot session")
	screen.free()
	routes.clear()
	fake = FakeApi.new()
	fake.tickets = [{"id": "t2", "state": "SEARCHING", "elapsed_ms": 1000, "fallback_offered": false}]
	fake.cancel_reply = {"id": "t2", "state": "CANCELLED"}
	screen = await _mm(fake, routes)
	await screen.call("cancel_search")
	_check.call(fake.count("POST /matchmaking/tickets/t2/cancel") == 1 and routes == ["competition"], "cancel search")
	screen.free()
	routes.clear()
	fake = FakeApi.new()
	fake.tickets = [{"id": "t3", "state": "SEARCHING", "elapsed_ms": 1000, "fallback_offered": false}]
	fake.cancel_reply = {"id": "t3", "state": "MATCH_FOUND", "session_id": "s2"}
	fake.session = {"id": "s2", "kind": "REAL", "duel_id": "d2", "opponent": {"kind": "PLAYER", "display_name": "Ada", "is_bot": false}}
	screen = await _mm(fake, routes)
	await screen.call("cancel_search")
	await _frames(3)
	_check.call(routes == ["ranked"] and fake.count("POST /matchmaking/sessions/s2/start") == 1,
		"a real match that landed before the cancel wins and opens the verified duel run")
	screen.free()
	routes.clear()
	fake = FakeApi.new()
	fake.tickets = [{"id": "t4", "state": "SEARCHING", "elapsed_ms": 1000, "fallback_offered": false},
		{"id": "t4", "state": "MATCH_FOUND", "session_id": "s4", "elapsed_ms": 2000}]
	fake.session = {"id": "s4", "kind": "REAL", "duel_id": "d4", "opponent": {"kind": "PLAYER", "display_name": "Ada", "is_bot": false}}
	screen = await _mm(fake, routes)
	await screen.call("_poll")
	await _frames(3)
	_check.call(routes == ["ranked"] and screen.get("view") == &"found"
		and screen.find_child("AiTag", true, false) == null, "two real players: match found, no AI tag, duel run starts")
	screen.free()
	routes.clear()
	fake = FakeApi.new()
	fake.tickets = [{"id": "t5", "state": "SEARCHING", "elapsed_ms": 15100, "fallback_offered": true}]
	fake.session = {"id": "s5", "kind": "BOT", "seed": SEED, "opponent": {"kind": "BOT", "difficulty": "easy", "is_bot": true}}
	screen = await _open(MATCHMAKING, func(s: Control) -> void:
		var store := _fresh_store("os37-mm-auto.json")
		store.data["auto_fallback"] = true
		s.set("api", fake.call_api)
		s.set("auto_poll", false)
		s.set("store", store)
		s.set("navigate", func(route: Callable) -> void: routes.append(str(route.get_method()))))
	await _frames(4)
	_check.call(fake.count("POST /matchmaking/tickets/t5/play-ai") == 1 and routes == ["ai_match"]
		and bool(fake.bodies[1].get("auto_bot_fallback", false)), "pre-enabled fallback plays the bot at 15 s")
	screen.free()
	routes.clear()
	fake = FakeApi.new()
	fake.tickets = [{"id": "t6", "state": "SEARCHING", "elapsed_ms": 1000, "fallback_offered": false},
		{"id": "t6", "state": "EXPIRED", "elapsed_ms": 30000}]
	screen = await _mm(fake, routes)
	screen.call("_foreground", false)
	screen.call("_foreground", true)
	await _frames(2)
	_check.call(screen.get("view") == &"message" and _text(screen, "StateTitle") == "OS37_SEARCH_EXPIRED"
		and screen.find_child("SearchAgain", true, false) != null, "back from the background after expiry offers a new search")
	screen.free()
	_offline()


func _hub() -> void:
	# Signed out keeps the hub from calling the network; the tiles still follow the server flags.
	_online(["FEATURE_ONLINE_AUTH"])
	OnlineService.player = {}
	var screen: Control = await _open("res://scenes/competition.tscn")
	var quick := screen.find_child("QuickMatchTile", true, false) as CompetitionModuleTile
	var ai := screen.find_child("AiBattleTile", true, false) as CompetitionModuleTile
	_check.call(quick != null and ai != null and quick.description_label.text == "OS19_COMING_SOON"
		and screen.find_child("ModuleGrid", true, false) != null, "Arena keeps Ranked/Duels and adds Quick Match + AI Battle")
	screen.free()
	_online()
	OnlineService.player = {}
	screen = await _open("res://scenes/competition.tscn")
	quick = screen.find_child("QuickMatchTile", true, false) as CompetitionModuleTile
	_check.call(quick.description_label.text == "OS37_QUICK_MATCH_DESC", "server flag turns Quick Match on")
	screen.free()
	_offline()


func _layout() -> void:
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for window: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * window.y / window.x))
			var screen: Control = await _open(AI_BATTLE, func(s: Control) -> void: s.set("store", _fresh_store("os37-layout.json")))
			await _frames(4)
			var body := screen.find_child("AiBattleBody", true, false) as Control
			var overflow: Array[String] = []
			for difficulty: String in AiBots.DIFFICULTIES:
				var row := screen.find_child("Difficulty_" + difficulty, true, false) as Control
				if row.get_combined_minimum_size().x > body.size.x + 1.0 or row.get_global_rect().end.x > _view.size.x + 1:
					overflow.append(difficulty)
			var start := screen.find_child("StartBattle", true, false) as Control
			_check.call(overflow.is_empty() and body.size.x <= _view.size.x and start.size.y >= ArenaPremiumTheme.px(44),
				"%s %dx%d: rows fit and Start Battle keeps its touch size %s" % [language, window.x, window.y, overflow])
			screen.free()
	_view.size = Vector2i(1080, 2337)
	TranslationServer.set_locale("en")

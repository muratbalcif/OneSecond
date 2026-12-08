extends RefCounted

## OS-34 Seasons + Ranked Play redesign: season states, countdown, rewards, history, league badges, ranked
## stats and history, duplicate-start guard, failure states, localization, layout and navigation.
## Screens read tests/os34_fixtures.gd through their `api` seam; nothing reaches a server.

const CP = preload("res://ui/competition/competition_premium.gd")
const Fixtures = preload("res://tests/os34_fixtures.gd")
const SEASONS: String = "res://scenes/season_dashboard.tscn"
const RANKED: String = "res://scenes/ranked_dashboard.tscn"
const FLAGS: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_RANKED_PLAY", "FEATURE_SEASONS",
	"FEATURE_GLOBAL_LEADERBOARDS"]
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932)]
const PLAYER: Dictionary = {"id": "test-player", "username": "tester", "displayName": "Tester", "accountState": "linked"}

var _check: Callable
var _runner: Node
var _view: SubViewport


## Records every request; `/competitive-runs/start` waits a frame so a second tap lands while the first is in flight.
class FakeApi:
	var scenario: String = ""
	var calls: Array[String] = []

	func call_api(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, _payload: Dictionary = {},
			_authenticated: bool = true) -> OnlineHttp.Reply:
		calls.append(path)
		if path == "/competitive-runs/start" and method == HTTPClient.METHOD_POST:
			await (Engine.get_main_loop() as SceneTree).process_frame
			var refused := OnlineHttp.Reply.new()
			refused.status = 503
			refused.code = "RANKED_UNAVAILABLE"
			return refused
		return Fixtures.reply(path, scenario)

	func count(prefix: String) -> int:
		return calls.filter(func(path: String) -> bool: return path.begins_with(prefix)).size()


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_base: Variant = OnlineService.get("_base")
	var saved_state: int = OnlineService.state
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os34-competition.json"))
	SaveService.store = SaveStore.new(directory.path_join("os34-competition.json"))
	SaveService.store.onboarding_complete = true
	OnlineService.set("_base", "https://tests.invalid")
	for flag: String in FLAGS:
		OnlineService.features[flag] = true
	OnlineService.player = PLAYER.duplicate()
	OnlineService.state = OnlineService.State.ONLINE
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_rules()
	_badges()
	_localization()
	await _season_states()
	await _countdown()
	await _rewards_and_history()
	await _ranked()
	await _ranked_history()
	await _duplicate_start()
	await _failures()
	await _layout()
	await _navigation()
	_view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player
	OnlineService.set("_base", saved_base)
	OnlineService.state = saved_state
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


func _rules() -> void:
	var s := CP.SeasonState
	_check.call(CP.season_state(true, true, "OFFLINE", {}, {}) == s.OFFLINE
		and CP.season_state(true, true, "INTERNAL", {}, {}) == s.ERROR, "network failures are never shown as no season")
	_check.call(CP.season_state(false, true, "", {}, {}) == s.FEATURE_DISABLED and CP.season_state(true, false, "", {}, {}) == s.SIGN_IN_REQUIRED,
		"disabled and signed-out states come before any request")
	_check.call(CP.season_state(true, true, "", {"status": "ACTIVE"}, {}) == s.ACTIVE_SEASON
		and CP.season_state(true, true, "", {"status": "FINALIZING"}, {}) == s.FINALIZING
		and CP.season_state(true, true, "", {"status": "COMPLETED"}, {}) == s.COMPLETED_SEASON
		and CP.season_state(true, true, "", {}, {"status": "SCHEDULED"}) == s.UPCOMING_SEASON
		and CP.season_state(true, true, "", {}, {}) == s.NO_ACTIVE_SEASON, "season lifecycle maps onto every screen state")
	var listing: Array = [{"status": "DRAFT", "starts_at": "2026-12-06T00:00:00.000Z"},
		{"status": "CANCELLED", "starts_at": "2026-12-06T00:00:00.000Z"},
		{"status": "SCHEDULED", "starts_at": "2026-12-01T00:00:00.000Z"}]
	_check.call(CP.upcoming_season(listing, Fixtures.SERVER_TIME).is_empty(), "draft, cancelled and past seasons are never upcoming")
	listing.append(Fixtures.SEASON_SCHEDULED)
	_check.call(CP.upcoming_season(listing, Fixtures.SERVER_TIME).get("id") == Fixtures.SEASON_SCHEDULED["id"], "the scheduled season is upcoming")
	var target: String = "2026-12-08T00:32:00.000Z"
	var left: int = CP.remaining_ms(target, Fixtures.SERVER_TIME, 0)
	_check.call(left == ((2 * 24 + 14) * 3600 + 32 * 60) * 1000, "countdown comes from server timestamps (%d)" % left)
	_check.call(CP.remaining_ms(target, Fixtures.SERVER_TIME, 60_000) == left - 60_000, "elapsed device time shortens the countdown")
	_check.call(CP.remaining_ms(target, "2026-12-09T00:00:00.000Z", 0) == 0 and CP.remaining_ms("bad", Fixtures.SERVER_TIME, 0) == -1,
		"countdown stops at zero and unreadable times give no countdown")
	_check.call(CP.format_countdown(-1) == CP.DASH, "no fake countdown without a target")
	var progress: Dictionary = CP.league_progress(Fixtures.data("/ranked/me", "bronze_history"))
	_check.call(progress["rp"] == 240 and progress["next"] == "silver" and progress["remaining"] == 260 and not progress["max"],
		"RP progress follows the server profile")
	var top: Dictionary = CP.league_progress(Fixtures.data("/ranked/me", "legend"))
	_check.call(top["max"] and top["next"] == "" and top["remaining"] == 0, "the top league has no next league")
	var empty: Dictionary = CP.stat_texts(Fixtures.data("/ranked/me", "bronze_empty"))
	_check.call(empty["games"] == "0" and empty["accuracy"] == CP.DASH and empty["reaction"] == CP.DASH, "stats without games show an em dash")
	var stats: Dictionary = CP.stat_texts(Fixtures.data("/ranked/me", "bronze_history"))
	_check.call(stats["games"] == "4" and stats["accuracy"] == "63%" and "470" in stats["reaction"], "stats bind server averages")
	_check.call(CP.rp_change_text(32) == "+32 RP" and CP.rp_change_text(-15) == "-15 RP" and CP.rp_change_text(0) == "0 RP"
		and CP.rp_change_color(32) != CP.rp_change_color(-15) and CP.rp_change_color(0) != CP.rp_change_color(32),
		"positive, negative and zero RP have their own text and colour")
	_check.call(CP.history_status_key({"event_kind": "abandon"}) == "OS34_RUN_ABANDONED"
		and CP.history_status_key({"event_kind": "match"}) == "OS34_RUN_COMPLETED", "abandoned runs are labelled")
	var r := CP.RewardState
	var rating: Dictionary = {"current_league": "gold", "eligible": true}
	_check.call(CP.reward_state("silver", rating, {}, "ACTIVE") == r.ELIGIBLE and CP.reward_state("diamond", rating, {}, "ACTIVE") == r.LOCKED
		and CP.reward_state("silver", rating, {}, "FINALIZING") == r.PENDING
		and CP.reward_state("gold", rating, {"status": "GRANTED", "final_league": "gold"}, "COMPLETED") == r.GRANTED
		and CP.reward_state("gold", rating, {"status": "NOT_ELIGIBLE"}, "COMPLETED") == r.NOT_ELIGIBLE
		and CP.reward_state("silver", {"current_league": "gold", "eligible": false}, {}, "ACTIVE") == r.LOCKED,
		"reward states read the server reward and eligibility only")


func _badges() -> void:
	var paths: Dictionary = {}
	var loaded: bool = true
	for league: String in ArenaPremiumTheme.LEAGUES:
		var art: Texture2D = ArenaPremiumTheme.league_texture(league)
		loaded = loaded and art != null and art.get_width() >= 32
		if art != null:
			paths[art.resource_path] = true
	_check.call(loaded and paths.size() == 7, "all seven league badges load as distinct textures")
	_check.call(ArenaPremiumTheme.league_texture("unknown") == ArenaPremiumTheme.league_texture("bronze"), "unknown leagues fall back to bronze")
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.RANKED_ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 16:
			missing.append(id)
	_check.call(missing.is_empty(), "every OS-34 illustration loads %s" % [missing])


func _localization() -> void:
	var keys: Dictionary = {}
	var pattern := RegEx.new()
	pattern.compile("\"(OS34_[A-Z0-9_]+)\"")
	for file: String in ["res://ui/competition/competition_premium.gd", "res://ui/competition/ranked_dashboard_screen.gd",
			"res://ui/competition/season_dashboard_screen.gd"]:
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(file)):
			keys[found.get_string(1)] = true
	for league: String in ArenaPremiumTheme.LEAGUES:
		keys["OS34_LEAGUE_" + league.to_upper()] = true
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				missing.append(key)
		_check.call(missing.is_empty() and keys.size() >= 40, "%s translates all %d OS-34 strings %s" % [language, keys.size(), missing])
	TranslationServer.set_locale("tr")
	_check.call(CP.league_name("legend") == "Efsane" and CP.league_name("silver") == "Gümüş", "Turkish league names")
	TranslationServer.set_locale("en")


func _open(path: String, scenario: String, page: StringName = &"main") -> Array:
	var fake := FakeApi.new()
	fake.scenario = scenario
	var screen := (load(path) as PackedScene).instantiate() as Control
	screen.set("api", fake.call_api)
	screen.set("page", page)
	_view.add_child(screen)
	await _frames(6)
	return [screen, fake]


func _has(screen: Node, node_name: String) -> bool:
	return screen.find_child(node_name, true, false) != null


func _season_states() -> void:
	var opened: Array = await _open(SEASONS, "no_season")
	var screen: Control = opened[0]
	_check.call(screen.get("state") == CP.SeasonState.NO_ACTIVE_SEASON and _has(screen, "NoActiveSeason")
		and not _has(screen, "CountdownValue") and not _has(screen, "SeasonLeaderboard"), "no season shows the empty card without a countdown")
	_check.call(_has(screen, "RankedPlay") and _has(screen, "SeasonRewards") and _has(screen, "SeasonHistory") and _has(screen, "PlayRanked"),
		"seasons always offer the three navigation cards and Play Ranked")
	_check.call((opened[1] as FakeApi).count("/seasons") >= 2, "no current season asks the public list for a scheduled one")
	screen.free()
	opened = await _open(SEASONS, "upcoming")
	screen = opened[0]
	var countdown := screen.find_child("CountdownValue", true, false) as Label
	_check.call(screen.get("state") == CP.SeasonState.UPCOMING_SEASON and countdown != null and countdown.text != CP.DASH
		and countdown.text.begins_with("02"), "upcoming season counts down to its start (%s)" % [countdown.text if countdown else ""])
	_check.call(not (screen.get("_upcoming") as Dictionary).get("status", "") == "DRAFT", "draft seasons stay hidden")
	screen.free()
	opened = await _open(SEASONS, "active")
	screen = opened[0]
	_check.call(screen.get("state") == CP.SeasonState.ACTIVE_SEASON and _has(screen, "ActiveSeason") and _has(screen, "SeasonLeaderboard")
		and _has(screen, "LeagueCard"), "active season shows the season card, progress and leaderboard")
	_check.call((opened[1] as FakeApi).count("/seasons/" + Fixtures.SEASON_ACTIVE["id"]) == 1, "active season loads the player's season record")
	var hero := screen.find_child("ActiveSeason", true, false) as Control
	var main_rewards := screen.find_child("SeasonRewardsPanel", true, false) as Control
	var bronze := main_rewards.find_child("Reward_bronze", true, false)
	var silver := main_rewards.find_child("Reward_silver", true, false)
	_check.call(hero.get_index() + 1 == main_rewards.get_index() and _has(hero, "SeasonTrophy")
		and _has(hero, "SeasonMatchProgress"), "the trophy and match progress sit above the inline rewards")
	_check.call((bronze.find_child("LeagueRange", true, false) as Label).text == "0 – 499 RP"
		and (silver.find_child("RewardAmount", true, false) as Label).text == "200 SC",
		"inline league range and amount come from the API fixture")
	var amount := silver.find_child("RewardAmount", true, false) as Label
	var progress := hero.find_child("SeasonMatchProgress", true, false) as Label
	_check.call(amount.get_line_count() == 1 and progress.get_line_count() == 1,
		"reward amount and match count stay on one line")

	screen.free()


func _countdown() -> void:
	var opened: Array = await _open(SEASONS, "upcoming")
	var screen: Control = opened[0]
	var fake: FakeApi = opened[1]
	var timer := screen.find_child("Countdown", true, false) as Timer
	_check.call(timer != null and not timer.is_stopped() and timer.wait_time >= 1.0, "countdown ticks locally, at most once a second")
	var before: int = fake.count("/seasons/current")
	await _frames(10)
	_check.call(fake.count("/seasons/current") == before, "the countdown does not poll the server")
	screen.set("_countdown_target", Fixtures.SERVER_TIME)
	screen.call("_tick")
	await _frames(6)
	_check.call(fake.count("/seasons/current") == before + 1, "reaching zero refreshes the season once")
	screen.free()


func _rewards_and_history() -> void:
	var opened: Array = await _open(SEASONS, "active")
	var screen: Control = opened[0]
	var fake: FakeApi = opened[1]
	screen.call("_set_page", &"rewards")
	await _frames(4)
	var cards: Array[Node] = screen.find_children("Reward_*", "", true, false)
	_check.call(cards.size() == Fixtures.REWARDS.size(), "one reward card per server reward (%d)" % cards.size())
	var states: Dictionary = {}
	for card: Node in cards:
		states[card.name] = ((card.find_child("RewardState", true, false) as StatusPill).label.text)
	_check.call(states.get("Reward_bronze") == TranslationServer.translate("OS34_REWARD_LOCKED")
		and states.get("Reward_legend") == TranslationServer.translate("OS34_REWARD_LOCKED"), "rewards stay locked until eligible")
	var claim: bool = false
	for node: Node in screen.find_children("*", "Button", true, false):
		claim = claim or "CLAIM" in str((node as Button).text).to_upper()
	_check.call(not claim and fake.count("/seasons/" + Fixtures.SEASON_ACTIVE["id"] + "/rewards") == 0,
		"rewards have no Claim button and nothing is acknowledged before a grant")
	screen.call("_set_page", &"history")
	await _frames(4)
	_check.call(screen.find_children("PastSeason", "", true, false).size() == 1, "season history lists completed seasons")
	screen.free()
	opened = await _open(SEASONS, "no_season")
	screen = opened[0]
	screen.call("_set_page", &"history")
	await _frames(4)
	_check.call(_has(screen, "NoPastSeasons") and _has(screen, "BackToSeasons"), "empty history explains itself and leads back")
	(screen as SafeScreen).handle_back()
	await _frames(2)
	_check.call(screen.get("page") == &"main" and _has(screen, "NoActiveSeason"), "Back from a seasons page returns to Seasons")
	screen.call("_set_page", &"rewards")
	await _frames(2)
	_check.call(screen.find_children("Reward_*", "", true, false).is_empty() and _has(screen, "BackToSeasons"),
		"no season shows no invented rewards")
	screen.free()


func _ranked() -> void:
	var opened: Array = await _open(RANKED, "bronze_empty")
	var screen: Control = opened[0]
	var badge := screen.find_child("LeagueBadge", true, false) as RankedLeagueBadge
	_check.call(badge != null and badge.league_id == "bronze", "ranked shows the server league badge")
	var games := screen.find_child("Games", true, false)
	var accuracy := screen.find_child("Accuracy", true, false)
	_check.call(_texts(games).has("0") and _texts(accuracy).has(CP.DASH) and _texts(screen.find_child("Reaction", true, false)).has(CP.DASH),
		"empty ranked stats show 0 games and em dashes")
	_check.call(_rows(screen).is_empty() and _texts(screen.find_child("RecentGames", true, false)).has("OS34_NO_RANKED_YET"),
		"empty recent games shows the empty state")
	screen.call("_show_leagues")
	await _frames(3)
	var dialog := screen.find_child("LeagueInfoDialog", false, false)
	var rows: int = 0
	for league: String in ArenaPremiumTheme.LEAGUES:
		rows += 1 if dialog != null and dialog.find_child("League_" + league, true, false) != null else 0
	_check.call(rows == 7, "league info lists all seven leagues (%d)" % rows)
	(screen as SafeScreen).handle_back()
	await _frames(4)
	_check.call(screen.find_child("LeagueInfoDialog", false, false) == null or not (screen.find_child("LeagueInfoDialog", false, false) as Control).visible,
		"Back closes the league dialog first")
	screen.free()
	opened = await _open(RANKED, "legend")
	screen = opened[0]
	badge = screen.find_child("LeagueBadge", true, false) as RankedLeagueBadge
	_check.call(badge.league_id == "legend" and not _texts(screen.find_child("LeagueCard", true, false)).any(
		func(text: String) -> bool: return "RP left" in text), "Legend shows no next league")
	_check.call(_texts(screen.find_child("LeagueCard", true, false)).has("5320 RP") or _texts(screen.find_child("LeagueCard", true, false)).has("5,320 RP"),
		"RP is the server value")
	screen.free()


func _ranked_history() -> void:
	var opened: Array = await _open(RANKED, "bronze_history")
	var screen: Control = opened[0]
	var fake: FakeApi = opened[1]
	var rows: Array[Node] = _rows(screen)
	_check.call(rows.size() == Fixtures.HISTORY.size(), "recent games list the server events (%d)" % rows.size())
	var changes: Array[String] = []
	for change: Node in rows:
		changes.append((change as Label).text)
	_check.call(changes == ["+32 RP", "-15 RP", "-20 RP", "0 RP"], "recent games show signed RP changes %s" % [changes])
	_check.call(rows.size() > 2 and _texts(rows[2].get_parent().get_parent()).any(func(text: String) -> bool:
			return text.contains(TranslationServer.translate("OS34_RUN_ABANDONED")) or text.contains("OS34_RUN_ABANDONED")),
		"abandoned run is labelled in the list")
	screen.call("_open_history")
	await _frames(3)
	_check.call(screen.get("page") == &"history" and _has(screen, "LoadMore"), "View All opens the paged history")
	screen.call("_load_more")
	await _frames(4)
	_check.call(fake.calls.any(func(path: String) -> bool: return path.begins_with("/ranked/history?cursor="))
		and _rows(screen).size() == Fixtures.HISTORY.size() + 1 and not _has(screen, "LoadMore"),
		"Load more appends the next page and stops at the last one")
	(screen as SafeScreen).handle_back()
	await _frames(2)
	_check.call(screen.get("page") == &"main" and _has(screen, "LeagueCard"), "Back from history returns to Ranked Play")
	screen.free()


func _duplicate_start() -> void:
	var opened: Array = await _open(RANKED, "bronze_empty")
	var screen: Control = opened[0]
	var fake: FakeApi = opened[1]
	screen.call("_play")
	await _frames(2)
	_check.call(screen.get("page") == &"prep" and fake.count("/competitive-runs/start") == 0, "Play Ranked opens the prep page before any run")
	screen.call("_start_ticket")
	screen.call("_start_ticket")
	(screen.find_child("StartMatch", true, false) as Button).pressed.emit()
	await _frames(4)
	_check.call(fake.count("/competitive-runs/start") == 1, "repeated taps request a single ranked run")
	_check.call(not screen.get("_starting") and not (screen.find_child("StartMatch", true, false) as Button).disabled,
		"a refused start can be retried")
	screen.free()


func _failures() -> void:
	for scenario: String in ["offline", "error"]:
		for path: String in [SEASONS, RANKED]:
			var opened: Array = await _open(path, scenario)
			var screen: Control = opened[0]
			var expected: String = "Offline" if scenario == "offline" else "Error"
			_check.call(_has(screen, expected) and _has(screen, "Retry") and not _has(screen, "NoActiveSeason"),
				"%s shows %s with Retry, never an empty season" % [path.get_file(), scenario])
			screen.free()
	OnlineService.player = {}
	for path: String in [SEASONS, RANKED]:
		var opened: Array = await _open(path, "bronze_empty")
		var screen: Control = opened[0]
		_check.call(_has(screen, "SignInNotice") and _has(screen, "SignIn") and (opened[1] as FakeApi).calls.is_empty(),
			"%s signed out asks to sign in without requests" % path.get_file())
		screen.free()
	OnlineService.player = PLAYER.duplicate()
	OnlineService.features["FEATURE_SEASONS"] = false
	OnlineService.features["FEATURE_RANKED_PLAY"] = false
	for path: String in [SEASONS, RANKED]:
		var opened: Array = await _open(path, "bronze_empty")
		_check.call(_has(opened[0], "Unavailable") and (opened[1] as FakeApi).calls.is_empty(), "%s disabled shows Unavailable" % path.get_file())
		(opened[0] as Node).free()
	OnlineService.features["FEATURE_SEASONS"] = true
	OnlineService.features["FEATURE_RANKED_PLAY"] = true


func _layout() -> void:
	var problems: Array[String] = []
	for physical: Vector2i in SIZES:
		_view.size = Vector2i(1080, roundi(1080.0 * physical.y / physical.x))
		for language: String in ["en", "tr"]:
			TranslationServer.set_locale(language)
			for target: Array in [[SEASONS, "active"], [SEASONS, "no_season"], [RANKED, "bronze_history"]]:
				var opened: Array = await _open(target[0], target[1])
				var screen: Control = opened[0]
				await _frames(3)
				var tag: String = "%s %dx%d %s/%s" % [language, physical.x, physical.y, str(target[0]).get_file(), target[1]]
				for node: Node in screen.find_children("*", "Control", true, false):
					var control := node as Control
					if not control.is_visible_in_tree() or not control is Button:
						continue
					var rect: Rect2 = control.get_global_rect()
					if rect.end.x > _view.size.x + 1.0 or rect.position.x < -1.0:
						problems.append("%s %s overflows %s" % [tag, node.name, rect])
					elif rect.end.y <= _view.size.y and minf(rect.size.x, rect.size.y) < ArenaPremiumTheme.px(43.5):
						problems.append("%s %s %s" % [tag, node.name, rect.size])
				screen.free()
	TranslationServer.set_locale("en")
	_view.size = Vector2i(1080, 2337)
	_check.call(problems.is_empty(), "Seasons and Ranked fit 360–430 pt in EN/TR with 44 pt targets %s" % [problems.slice(0, 6)])


func _navigation() -> void:
	for path: String in [SEASONS, RANKED]:
		var opened: Array = await _open(path, "no_season")
		var nav: ArcadeBottomNavigation = (opened[0] as Node).get("_navigation")
		_check.call(nav != null and nav.active_destination == 1, "%s keeps Competition selected" % path.get_file())
		(opened[0] as Node).free()


## Sibling rows get unique names from Godot, so rows are counted by their RP label instead.
func _rows(screen: Node) -> Array[Node]:
	return screen.find_children("RPChange", "Label", true, false)


func _texts(root: Node) -> Array[String]:
	var found: Array[String] = []
	if root == null:
		return found
	for node: Node in root.find_children("*", "Label", true, false):
		found.append((node as Label).text)
	return found


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame

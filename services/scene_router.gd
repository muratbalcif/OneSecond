extends Node

const GAMEPLAY_PATH: String = "res://scenes/gameplay.tscn"
const PROGRESSION_PATH: String = "res://scenes/progression.tscn"
const RANKED_PATH: String = "res://scenes/ranked.tscn"
const ONLINE_PATH: String = "res://scenes/online.tscn"
const COMPETITION_PATH: String = "res://scenes/competition.tscn"
const COMPETITION_LEADERBOARDS_PATH: String = "res://scenes/competition_leaderboards.tscn"
const RANKED_DASHBOARD_PATH: String = "res://scenes/ranked_dashboard.tscn"
const RANKED_RESULT_PATH: String = "res://scenes/ranked_result.tscn"
const DAILY_DASHBOARD_PATH: String = "res://scenes/daily_dashboard.tscn"
const DAILY_RESULT_PATH: String = "res://scenes/daily_result.tscn"
const FRIENDS_DASHBOARD_PATH: String = "res://scenes/friends_dashboard.tscn"
const DUELS_DASHBOARD_PATH: String = "res://scenes/duels_dashboard.tscn"
const DUEL_RESULT_PATH: String = "res://scenes/duel_result.tscn"
const SEASON_DASHBOARD_PATH: String = "res://scenes/season_dashboard.tscn"
const SHOP_PATH: String = "res://scenes/cosmetic_shop.tscn"
const AUTH_PATH: String = "res://scenes/auth.tscn"
const SETTINGS_PATH: String = "res://scenes/settings.tscn"
const AI_BATTLE_PATH: String = "res://scenes/ai_battle.tscn"
const MATCHMAKING_PATH: String = "res://scenes/matchmaking.tscn"
const AI_BATTLE_RESULT_PATH: String = "res://scenes/ai_battle_result.tscn"
const NOTIFICATION_CENTER_PATH: String = "res://scenes/notification_center.tscn"

var _ranked_result: Dictionary = {}
var _daily_result: Dictionary = {}
var _duel_id: String = ""
var _friend_profile_id: String = ""
var _ai_result: Dictionary = {}
## Last Match Setup choice; Quick Match sends it with every search ("find new" reuses it).
var match_rules: Dictionary = {}
var _secondary_profile: bool = false
var _customize_from_profile: bool = false

var _pending: bool = false
## Bottom-navigation destinations, loaded on a worker thread once a screen is idle so a tab tap only instantiates.
const TAB_SCENES: PackedStringArray = ["res://scenes/main_menu.tscn", COMPETITION_PATH, "res://scenes/mode_selection.tscn", SHOP_PATH, PROGRESSION_PATH]
var _prefetched: Dictionary = {}


func menu() -> void:
	_request("res://scenes/main_menu.tscn")


func preferred_configuration() -> RunConfiguration:
	var mode: StringName = SaveService.store.preferred_mode()
	var duration: int = 1000 if mode in [&"extreme", &"zen"] else SaveService.store.round_duration_ms
	var category: StringName = SaveService.store.preferred_category() if mode in [&"category_master", &"zen"] else &""
	var level: int = SaveService.store.preferred_practice_difficulty() if mode == &"zen" else 0
	var requested: RunConfiguration = ModePresentation.configured_run(mode, duration, category, level)
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var validated: RunConfiguration = requested.validated(registry) as RunConfiguration
	if validated != null:
		return validated
	return ModePresentation.configured_run(&"classic", SaveService.store.round_duration_ms, &"", 0)


func play(configuration: RunConfiguration = null) -> void:
	var requested: RunConfiguration = preferred_configuration() if configuration == null else configuration
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var validated: RunConfiguration = requested.validated(registry) as RunConfiguration
	if validated == null:
		if requested.daily_challenge != null:
			progression(&"daily")
		else:
			configure_mode(requested.mode_id)
		return
	_request(GAMEPLAY_PATH, 0, &"", validated)


func library() -> void:
	_request("res://scenes/game_library.tscn")


## Untimed single-game practice in Zen: no records, RP or verified rewards; failures retry the same game.
func practice(game_id: StringName, tier: int) -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	for definition: MiniGameDefinition in registry.definitions:
		if definition.id == game_id:
			var run: RunConfiguration = ModePresentation.configured_run(&"zen", GameCatalog.practice_duration(definition), &"",
				GameCatalog.practice_level(definition, tier))
			run.practice_game = game_id
			run.allow_multitouch = true
			run.allow_color_only = true
			play(run)
			return


func modes() -> void:
	_request("res://scenes/mode_selection.tscn")


func configure_mode(mode: StringName) -> void:
	if GameModeRegistry.by_id(mode) == null:
		modes()
		return
	_request("res://scenes/mode_configuration.tscn", 0, mode)


func statistics() -> void:
	_request("res://scenes/statistics.tscn")


## Profile opened from inside Player Progression keeps a Back button to it (OS-33 §6); from the bottom
## navigation it is a root destination.
func profile(secondary: bool = false) -> void:
	_secondary_profile = secondary
	_request(PROGRESSION_PATH, 0, &"profile")


func progression(page: StringName = &"dashboard") -> void:
	_request(PROGRESSION_PATH, 0, page)


func online(page: StringName = &"account") -> void:
	if page == &"friends":
		friends_dashboard()
		return
	_request(ONLINE_PATH, 0, page)


func auth(page: StringName = &"sign_in") -> void:
	_request(AUTH_PATH, 0, page)


## With a player ID the screen opens on that public profile.
func friends_dashboard(profile_id: String = "") -> void:
	_friend_profile_id = profile_id
	_request(FRIENDS_DASHBOARD_PATH)


func duels_dashboard() -> void:
	_request(DUELS_DASHBOARD_PATH)


func duel_result(id: String) -> void:
	_duel_id = id
	_request(DUEL_RESULT_PATH)


func season_dashboard() -> void:
	_request(SEASON_DASHBOARD_PATH)


func competition() -> void:
	_request(COMPETITION_PATH)


func competition_leaderboards() -> void:
	_request(COMPETITION_LEADERBOARDS_PATH)


func ranked_dashboard() -> void:
	_request(RANKED_DASHBOARD_PATH)


func ranked_result(data: Dictionary) -> void:
	_ranked_result = data.duplicate(true)
	_request(RANKED_RESULT_PATH)


func daily_dashboard() -> void:
	_request(DAILY_DASHBOARD_PATH)


func daily_result(data: Dictionary) -> void:
	_daily_result = data.duplicate(true)
	_request(DAILY_RESULT_PATH)


func ranked(data: Dictionary) -> bool:
	var ticket: RankedTicket = RankedTicket.parse(data)
	if ticket == null or _pending:
		return false
	_request(RANKED_PATH, 0, &"", null, null, -1, 0, ticket)
	return true


## OS-37 AI Battle difficulty screen, Quick Match search, an AI match (same catalog runner as ranked) and its result.
func ai_battle() -> void:
	_request(AI_BATTLE_PATH)


func matchmaking(rules: Dictionary = {}) -> void:
	if not rules.is_empty():
		match_rules = rules
	_request(MATCHMAKING_PATH)


func current_match_rules() -> Dictionary:
	return match_rules if not match_rules.is_empty() else MatchRules.make()


## Quick Match entry: Match Setup sheet first, then the search with the chosen rules.
func quick_match(host: Node) -> void:
	MatchSetupSheet.present(host, MatchSetupSheet.Kind.QUICK_MATCH).confirmed.connect(matchmaking)


func ai_match(ticket: RankedTicket) -> bool:
	if ticket == null or not ticket.is_ai_battle() or _pending:
		return false
	_request(RANKED_PATH, 0, &"", null, null, -1, 0, ticket)
	return true


func ai_battle_result(data: Dictionary) -> void:
	_ai_result = data.duplicate(true)
	_request(AI_BATTLE_RESULT_PATH)


## OS-40 Notification Center (inbox).
func notification_center() -> void:
	_request(NOTIFICATION_CENTER_PATH)


func tutorial() -> void:
	_request("res://scenes/tutorial.tscn")


func settings(page: StringName = &"hub") -> void:
	_request(SETTINGS_PATH, 0, page)


## The Shop tab opens Customize; the full store (SC packs, bundles, premium) stays behind the wallet's plus.
func shop(focus: StringName = &"customization") -> void:
	_request(SHOP_PATH, 0, focus)


func shop_sc() -> void:
	shop(&"sc")


func customization() -> void:
	_customize_from_profile = true
	_request(SHOP_PATH, 0, &"customization")


func game_over(score: int, reason: StringName, configuration: RunConfiguration = null,
		performance: RunPerformance = null, previous_best: int = -1, result_token: int = 0) -> void:
	_request("res://scenes/game_over.tscn", score, reason, configuration, performance, previous_best, result_token)


func _request(path: String, score: int = 0, reason: StringName = &"",
		configuration: RunConfiguration = null, performance: RunPerformance = null, previous_best: int = -1, result_token: int = 0, ticket: RankedTicket = null) -> void:
	if _pending:
		return
	_pending = true
	_change.call_deferred(path, score, reason, configuration, performance, previous_best, result_token, ticket)


func _change(path: String, score: int, reason: StringName, configuration: RunConfiguration,
		performance: RunPerformance, previous_best: int, result_token: int, ticket: RankedTicket) -> void:
	var started: int = Time.get_ticks_usec()
	var packed := _packed(path)
	if packed == null:
		_pending = false
		push_error("Could not load scene %s" % path)
		return
	var scene: Node = packed.instantiate()
	var screen := scene as MenuScreen
	if screen != null:
		screen.run_score = score
		screen.failure_reason = reason
		screen.run_configuration = configuration
		screen.run_performance = performance
		screen.previous_best = previous_best
		screen.result_token = result_token
	elif path == GAMEPLAY_PATH:
		scene.set("run_configuration", configuration)
	elif path == RANKED_PATH:
		scene.set("ticket", ticket)
	elif path == RANKED_RESULT_PATH:
		scene.set("receipt", _ranked_result)
		_ranked_result = {}
	elif path == DAILY_RESULT_PATH:
		scene.set("receipt", _daily_result)
		_daily_result = {}
	elif path in [PROGRESSION_PATH, ONLINE_PATH, AUTH_PATH, SETTINGS_PATH]:
		scene.set("page", reason)
		if path == PROGRESSION_PATH:
			scene.set("secondary", _secondary_profile and reason == &"profile")
			_secondary_profile = false
			scene.set("from_home", get_tree().current_scene is MenuScreen)
	elif path == AI_BATTLE_RESULT_PATH:
		scene.set("result", _ai_result)
		_ai_result = {}
	elif path == DUEL_RESULT_PATH:
		scene.set("duel_id", _duel_id)
		_duel_id = ""
	elif path == FRIENDS_DASHBOARD_PATH:
		scene.set("_profile_id", _friend_profile_id)
		_friend_profile_id = ""
	elif path in [COMPETITION_PATH, COMPETITION_LEADERBOARDS_PATH, RANKED_DASHBOARD_PATH,
			DAILY_DASHBOARD_PATH, DUELS_DASHBOARD_PATH, NOTIFICATION_CENTER_PATH]:
		pass
	elif path == SHOP_PATH:
		scene.set("page", reason)
		scene.set("from_profile", _customize_from_profile and reason == &"customization")
		_customize_from_profile = false
	elif path == "res://scenes/mode_configuration.tscn":
		scene.set("mode_id", reason)
	if scene is Control:
		scene.ready.connect(_present_scene.bind(scene, path), CONNECT_ONE_SHOT)
		if OS.is_debug_build():
			scene.ready.connect(_log_timing.bind(path, started), CONNECT_ONE_SHOT)
	var previous := get_tree().current_scene as Control
	if previous != null:
		TransitionController.cancel(previous)
		ButtonFeedback.cancel_tree(previous)
	var error: Error = get_tree().change_scene_to_node(scene)
	if error != OK:
		scene.free()
		push_error("Could not open scene %s: %s" % [path, error_string(error)])
	_pending = false


func _packed(path: String) -> PackedScene:
	if _prefetched.has(path):
		_prefetched.erase(path)
		# Finished: returns at once; still loading: waits for the worker instead of loading a second time.
		var threaded := ResourceLoader.load_threaded_get(path) as PackedScene
		if threaded != null:
			return threaded
	return load(path) as PackedScene


## Quitting while a tab is still loading on a worker parses its scripts against a half-torn-down engine.
func _exit_tree() -> void:
	for path: String in _prefetched:
		ResourceLoader.load_threaded_get(path)
	_prefetched.clear()


## Starts threaded loads of the navigation tabs not yet in the resource cache (no main-thread work).
func prefetch_tabs() -> void:
	for path: String in TAB_SCENES:
		if _prefetched.has(path) or ResourceLoader.has_cached(path):
			continue
		if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
			_prefetched[path] = true


## Debug builds: "SCENE_TIMING <scene> ready=<ms> first_frame=<ms>" in the log, for on-device profiling.
func _log_timing(path: String, started: int) -> void:
	var ready_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	await RenderingServer.frame_post_draw
	print("SCENE_TIMING %s ready=%.1fms first_frame=%.1fms" % [path.get_file(), ready_ms,
		(Time.get_ticks_usec() - started) / 1000.0])


func _present_scene(screen: Control, path: String) -> void:
	CosmeticService.apply_to_tree(screen)
	ButtonFeedback.attach_tree(screen, FeedbackService.ui_click, _reduced_motion)
	TransitionController.enter(screen, SettingsService.reduced_motion or SaveService.store.effect_intensity == 0,
		path != GAMEPLAY_PATH)
	match path:
		GAMEPLAY_PATH: AudioService.set_music_state(&"gameplay")
		"res://scenes/game_over.tscn": AudioService.set_music_state(&"game_over")
		_: AudioService.set_music_state(&"menu")


func _reduced_motion() -> bool:
	return SettingsService.reduced_motion or SaveService.store.effect_intensity == 0

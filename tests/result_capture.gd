extends Node

## Manual capture of the Classic and Ranked result screens (needs a window, not headless):
## godot --path . res://tests/result_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## Classic: new record (rewarded cards shown) and a plain game over. Ranked: gain, promotion, demotion with
## negative RP, and pending verification. The API base points at an unreachable local port; the league table
## is the server's shape passed through show_progress().

const GAME_OVER: String = "res://scenes/game_over.tscn"
const RANKED: String = "res://scenes/ranked_result.tscn"
const LEAGUES: Array = [
	{"id": "bronze", "min_rp": 0}, {"id": "silver", "min_rp": 500}, {"id": "gold", "min_rp": 1000},
	{"id": "platinum", "min_rp": 1750}, {"id": "diamond", "min_rp": 2500}, {"id": "master", "min_rp": 3500},
	{"id": "legend", "min_rp": 5000},
]


static func performance() -> RunPerformance:
	var summary := RunPerformance.new()
	summary.mode_id = &"classic"
	summary.successful_rounds = 26
	summary.failed_rounds = 1
	summary.highest_difficulty = 3
	summary.longest_streak = 26
	summary.reaction_count = 26
	summary.reaction_total_usec = 26 * 387000
	summary.progression_xp = 865
	summary.progression_achievements = ["ACH_A", "ACH_B", "ACH_C", "ACH_D", "ACH_E", "ACH_F", "ACH_G"]
	return summary


static func classic(screen: Node, record: bool) -> void:
	ResultSessionService.active = null
	var configuration := RunConfiguration.new(2000)
	screen.set("run_score", 26)
	screen.set("failure_reason", &"ROUND_WRONG_LANE" if record else &"ROUND_TIMEOUT")
	screen.set("run_configuration", configuration)
	screen.set("run_performance", performance())
	screen.set("previous_best", 20 if record else 30)


static func receipt(status: String, previous: int, delta: int, league: String, promoted: bool = false,
		demoted: bool = false) -> Dictionary:
	return {"status": status, "score": 9, "round_outcomes": ["success", "success", "success", "success", "failed",
			"success", "success", "success", "success", "success"],
		"rating": {"previous_rating": previous, "rating_delta": delta, "current_rating": previous + delta,
			"previous_league": league, "current_league": league, "promoted": promoted, "demoted": demoted,
			"season_id": null, "stats": {"correct": 9, "incorrect": 1, "timeouts": 0, "average_reaction_ms": 502,
				"accuracy": 0.9}}}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	var folder: String = args[0]
	var window_size := Vector2i(390, 844)
	if args.size() > 1 and "x" in args[1]:
		var parts: PackedStringArray = args[1].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var locale: String = args[2] if args.size() > 2 else "en"
	var prefix: String = args[3] if args.size() > 3 else "after"
	get_window().size = window_size
	TranslationServer.set_locale(locale)
	OnlineService.set("_base", "http://127.0.0.1:9")
	OnlineService.features = {"FEATURE_REWARDED_CONTINUE": true, "FEATURE_REWARDED_DOUBLE_SCORE": true}
	var path: String = folder.path_join("result-capture.json")
	DirAccess.remove_absolute(path)
	SaveService.store = SaveStore.new(path)
	SaveService.store.onboarding_complete = true
	await _shot(folder, "%s_classic_record_%s.png" % [prefix, locale], GAME_OVER, func(s: Node) -> void: classic(s, true))
	await _shot(folder, "%s_classic_record_scrolled_%s.png" % [prefix, locale], GAME_OVER,
		func(s: Node) -> void: classic(s, true), Callable(), true)
	await _shot(folder, "%s_classic_plain_%s.png" % [prefix, locale], GAME_OVER, func(s: Node) -> void: classic(s, false))
	var progress := func(s: Node) -> void:
		var rating: Dictionary = s.get("receipt").get("rating", {})
		if not rating.is_empty():
			s.call("show_progress", str(rating["current_league"]), int(rating["current_rating"]), LEAGUES)
	await _shot(folder, "%s_ranked_gain_%s.png" % [prefix, locale], RANKED,
		func(s: Node) -> void: s.set("receipt", receipt("ACCEPTED", 0, 34, "bronze")), progress)
	await _shot(folder, "%s_ranked_gain_scrolled_%s.png" % [prefix, locale], RANKED,
		func(s: Node) -> void: s.set("receipt", receipt("ACCEPTED", 0, 34, "bronze")), progress, true)
	var promoted: Dictionary = receipt("ACCEPTED", 480, 42, "silver", true)
	promoted["rating"]["previous_league"] = "bronze"
	await _shot(folder, "%s_ranked_promoted_%s.png" % [prefix, locale], RANKED,
		func(s: Node) -> void: s.set("receipt", promoted), progress)
	var demoted: Dictionary = receipt("ACCEPTED", 510, -24, "bronze", false, true)
	demoted["rating"]["previous_league"] = "silver"
	await _shot(folder, "%s_ranked_demoted_%s.png" % [prefix, locale], RANKED,
		func(s: Node) -> void: s.set("receipt", demoted), progress)
	await _shot(folder, "%s_ranked_review_%s.png" % [prefix, locale], RANKED,
		func(s: Node) -> void: s.set("receipt", {"status": "REVIEW_REQUIRED"}))
	DirAccess.remove_absolute(path)
	get_tree().quit()


func _shot(folder: String, file: String, scene: String, setup: Callable, after: Callable = Callable(),
		scrolled: bool = false) -> void:
	var screen := (load(scene) as PackedScene).instantiate() as Control
	setup.call(screen)
	add_child(screen)
	if after.is_valid():
		after.call(screen)
	for frame: int in range(70):
		await get_tree().process_frame
	if scrolled:
		for node: Node in screen.find_children("*", "ScrollContainer", true, false):
			(node as ScrollContainer).scroll_vertical = 100000
		for frame: int in range(10):
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(file))
	screen.free()

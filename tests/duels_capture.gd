extends Node

## Manual capture of the Duels screen (needs a window, not headless):
## godot --path . res://tests/duels_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## States: signed out, empty dashboard, populated Active / Invitations / History tabs, friend select.
## The API base points at an unreachable local port, so nothing reaches a real server; the dashboard data is
## server-shaped fixture rows fed through render() / render_friends().

const DUELS: String = "res://scenes/duels_dashboard.tscn"
const RESULT: String = "res://scenes/duel_result.tscn"
const FEATURES: Dictionary = {"FEATURE_DUELS": true, "FEATURE_FRIENDS": true, "FEATURE_QUICK_MATCH": true,
	"FEATURE_AI_MATCHMAKING_FALLBACK": true, "FEATURE_AI_BATTLE": true}
const PLAYER: Dictionary = {"id": "me", "display_name": "Capture"}
const STATS: Dictionary = {"wins": 12, "losses": 7, "draws": 2, "current_win_streak": 3}


static func items() -> Array:
	return [
		{"id": "a1", "state": "ACCEPTED", "can_start": true, "rounds": 10, "opponent": {"display_name": "NeonFox", "avatar_id": "avatar_default"}},
		{"id": "a2", "state": "WAITING_FOR_OPPONENT", "own_score": 84, "opponent_pending": true, "rounds": 10,
			"opponent": {"display_name": "PixelRay"}},
		{"id": "i1", "state": "INVITED", "incoming": true, "opponent": {"display_name": "QuickSam"}},
		{"id": "i2", "state": "INVITED", "incoming": false, "opponent": {"display_name": "Mira"}},
		{"id": "h1", "state": "COMPLETED", "own_score": 92, "opponent_score": 77, "outcome": "WIN", "winner_id": "me",
			"opponent": {"display_name": "NeonFox"}},
		{"id": "h2", "state": "COMPLETED", "own_score": 60, "opponent_score": 71, "outcome": "WIN", "winner_id": "x",
			"opponent": {"display_name": "Kaan"}},
		{"id": "h3", "state": "COMPLETED", "own_score": 70, "opponent_score": 70, "outcome": "DRAW",
			"opponent": {"display_name": "Lia"}},
	]


## /duels/:id documents as JSON delivers them (numbers are floats).
static func result(outcome: String, winner: String) -> Dictionary:
	return {"id": "h1", "state": "COMPLETED", "rounds": 10.0, "own_score": 10.0, "opponent_score": 7.0,
		"outcome": outcome, "winner_id": winner, "can_rematch": true, "rewards": {"total_sc": 25.0},
		"own_stats": {"correct": 10.0, "timeouts": 0.0, "reaction_ms": 636.0},
		"opponent_stats": {"correct": 7.0, "timeouts": 1.0, "reaction_ms": 812.0},
		"opponent": {"id": "x", "display_name": "NeonFox"}}


static func waiting() -> Dictionary:
	return {"id": "h1", "state": "WAITING_FOR_OPPONENT", "opponent_pending": true, "own_score": 8.0, "rounds": 10.0,
		"outcome": null, "can_start": false, "opponent": {"id": "x", "display_name": "NeonFox"}}


static func forfeit() -> Dictionary:
	var data: Dictionary = result("FORFEIT_WIN", "me")
	data.merge({"opponent_score": null, "rewards": null,
		"opponent_stats": {"correct": null, "timeouts": null, "reaction_ms": null}}, true)
	return data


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
	OnlineService.features = FEATURES.duplicate()
	OnlineService.player = {}
	await _shot(folder, prefix, locale, "signed_out", func(_s: Node) -> void: pass)
	OnlineService.player = PLAYER.duplicate()
	await _shot(folder, prefix, locale, "empty", func(s: Node) -> void: s.render({}, []))
	for tab: int in 3:
		await _shot(folder, prefix, locale, "tab%d" % tab, func(s: Node) -> void:
			s.render(STATS, items())
			s._show_tab(tab))
	await _shot(folder, prefix, locale, "scrolled", func(s: Node) -> void: s.render(STATS, items()), true)
	await _shot(folder, prefix, locale, "friends", func(s: Node) -> void:
		s._select_mode = true
		s._generation += 1
		s._clear(s._state)
		s.render_friends([{"display_name": "NeonFox", "level": 12, "public_code": "RR-1"},
			{"display_name": "Mira", "level": 4, "public_code": "RR-2"}]))
	for state: Array in [["win", result("WIN", "me")], ["loss", result("WIN", "x")], ["forfeit", forfeit()],
			["waiting", waiting()],
			["draw", result("DRAW", "")], ["no_contest", {"state": "COMPLETED", "outcome": "NO_CONTEST", "can_rematch": true}]]:
		await _shot(folder, prefix, locale, "result_" + state[0], func(s: Node) -> void: s.render(state[1]), false, RESULT)
	OnlineService.features["FEATURE_NOTIFICATION_INBOX"] = true
	var fake: Script = load("res://tests/os49_notifications.gd").FakeInbox
	for state: String in ["list", "empty", "offline"]:
		var inbox: RefCounted = fake.new()
		if state == "list":
			inbox.set("rows", fake.call("samples", locale))
		elif state == "offline":
			inbox.set("fail", 0)
		var screen := (load("res://scenes/notification_center.tscn") as PackedScene).instantiate() as Control
		screen.set("inbox", inbox)
		add_child(screen)
		for frame: int in range(20):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("%s_notifications_%s_%s.png" % [prefix, state, locale]))
		screen.free()
	get_tree().quit()


func _shot(folder: String, prefix: String, locale: String, state: String, setup: Callable, scrolled: bool = false,
		scene: String = DUELS) -> void:
	var screen := (load(scene) as PackedScene).instantiate() as Control
	add_child(screen)
	await get_tree().process_frame
	setup.call(screen)
	for frame: int in range(20):
		await get_tree().process_frame
	if scrolled:
		for node: Node in screen.find_children("*", "ScrollContainer", true, false):
			(node as ScrollContainer).scroll_vertical = 100000
		for frame: int in range(10):
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("%s_duels_%s_%s.png" % [prefix, state, locale]))
	screen.free()

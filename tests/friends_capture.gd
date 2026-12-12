extends Node

## Manual capture of the Friends screen (needs a window, not headless):
## godot --path . res://tests/friends_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## The API base points at an unreachable local port, so nothing reaches a real server. Populated states are
## server-shaped fixture rows fed straight into the card builders after the network loads are cancelled.

const FRIENDS: String = "res://scenes/friends_dashboard.tscn"
const FEATURES: Dictionary = {"FEATURE_FRIENDS": true, "FEATURE_DUELS": true}
const ME: Dictionary = {"id": "me", "username": "capture_01", "publicCode": "OS-CAP234", "avatarId": "avatar_default"}


static func friends() -> Array:
	return [
		{"id": "f1", "username": "NeonFox", "display_name": "NeonFox", "level": 42, "league": "diamond", "rating_points": 2410, "presence": "ONLINE"},
		{"id": "f2", "username": "pixel_ray", "display_name": "PixelRay", "level": 28, "league": "gold", "rating_points": 1630, "presence": "OFFLINE"},
		{"id": "f3", "username": "mira", "display_name": "mira", "level": 35, "league": null, "rating_points": null, "presence": "UNKNOWN"},
	]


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
	OnlineService.player = {"id": "guest", "accountState": "anonymous", "avatarId": "avatar_default"}
	await _shot(folder, prefix, locale, "guest", func(_s: Node) -> void: pass)
	OnlineService.player = ME.duplicate()
	await _shot(folder, prefix, locale, "friends", func(s: Node) -> void:
		s._pending_badge = 1
		s._rebuild()
		s._generation += 1
		var results: VBoxContainer = s._section(s._results, "fr_search", "OS45_SEARCH_RESULTS")
		s._player_card(results, {"id": "s1", "username": "Mehmet", "display_name": "Mehmet", "level": 1, "league": "bronze",
			"rating_points": 0, "friendship_status": "PENDING_OUTGOING", "request_id": "r1"}, "search")
		s._clear(s._state)
		s._section(s._state, "fr_tab_friends", "OS45_MY_FRIENDS")
		for item: Dictionary in friends():
			s._player_card(s._state, item, "friend"))
	await _shot(folder, prefix, locale, "requests", func(s: Node) -> void:
		s._pending_badge = 1
		s._tab = "requests"
		s._rebuild()
		s._generation += 1
		s._clear(s._state)
		s._player_card(s._state, {"id": "q1", "username": "QuickSam", "display_name": "QuickSam", "level": 9,
			"league": "silver", "rating_points": 880, "request_id": "r2"}, "incoming")
		s._player_card(s._state, {"id": "n1", "username": "new_player", "display_name": "new_player", "level": 3,
			"league": "bronze", "rating_points": 40, "friendship_status": "NONE"}, "search"))
	await _shot(folder, prefix, locale, "offline", func(s: Node) -> void:
		s._tab = "friends"
		s._rebuild())
	await _shot(folder, prefix, locale, "profile", func(s: Node) -> void:
		s._profile_id = "f1"
		s._rebuild()
		s._generation += 1
		s._clear(s._state)
		s.render_profile({"id": "f1", "username": "NeonFox", "display_name": "NeonFox", "level": 42, "league": "diamond",
			"rating_points": 2410, "presence": "ONLINE", "friendship_status": "FRIENDS", "ranked_games": 318,
			"average_accuracy": 0.874, "best_competitive_score": 96, "highest_league": "master", "duel_available": true}))
	get_tree().quit()


func _shot(folder: String, prefix: String, locale: String, state: String, setup: Callable) -> void:
	var screen := (load(FRIENDS) as PackedScene).instantiate() as Control
	add_child(screen)
	await get_tree().process_frame
	setup.call(screen)
	for frame: int in range(40):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("%s_friends_%s_%s.png" % [prefix, state, locale]))
	screen.free()

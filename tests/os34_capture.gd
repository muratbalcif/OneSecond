extends Node

## Manual capture for the OS-34 report (needs a window, not headless):
## godot --path . res://tests/os34_capture.tscn -- /absolute/output/folder prefix [WxH] [name ...]
## Replaces OnlineService's HTTP client with tests/os34_fixtures.gd for this process only, so the screens
## (old or new) render real layouts without a server. Fixture values never leave this tool.

const Fixtures = preload("res://tests/os34_fixtures.gd")
const SEASONS: String = "res://scenes/season_dashboard.tscn"
const RANKED: String = "res://scenes/ranked_dashboard.tscn"
## [file name, scene, scenario, locale, after-load action]
const SHOTS: Array[Array] = [
	["seasons_no_active", SEASONS, "no_season", "en", ""],
	["seasons_upcoming", SEASONS, "upcoming", "en", ""],
	["seasons_active", SEASONS, "active", "en", ""],
	["seasons_active_tr", SEASONS, "active", "tr", ""],
	["seasons_rewards", SEASONS, "active", "en", "rewards"],
	["seasons_history", SEASONS, "active", "en", "history"],
	["seasons_tr", SEASONS, "no_season", "tr", ""],
	["ranked_bronze", RANKED, "bronze_empty", "en", ""],
	["ranked_recent_games", RANKED, "bronze_history", "en", ""],
	["ranked_history", RANKED, "bronze_history", "en", "history"],
	["ranked_legend", RANKED, "legend", "en", ""],
	["ranked_leagues", RANKED, "bronze_history", "en", "leagues"],
	["ranked_tr", RANKED, "bronze_empty", "tr", ""],
	["seasons_offline", SEASONS, "offline", "en", ""],
	["ranked_signed_out", RANKED, "signed_out", "en", ""],
]

var _folder: String


class FakeHttp extends OnlineHttp:
	var scenario: String = ""

	func send(url: String, _method: HTTPClient.Method, _headers: PackedStringArray = [], _body: String = "",
			_retry_safe: bool = false) -> OnlineHttp.Reply:
		return Fixtures.reply(url.get_slice(OnlineService.PREFIX, 1), scenario)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	_folder = args[0]
	var prefix: String = args[1] if args.size() > 1 else "after"
	var window_size := Vector2i(390, 844)
	if args.size() > 2 and "x" in args[2]:
		var parts: PackedStringArray = args[2].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var only: PackedStringArray = args.slice(3) if args.size() > 3 else PackedStringArray()
	get_window().size = window_size
	DirAccess.remove_absolute(_folder.path_join("os34-capture.json"))
	SaveService.store = SaveStore.new(_folder.path_join("os34-capture.json"))
	SaveService.store.onboarding_complete = true
	var notification_callback := Callable(NotificationService, "_on_online_changed")
	if OnlineService.changed.is_connected(notification_callback):
		OnlineService.changed.disconnect(notification_callback)
	var http := FakeHttp.new()
	OnlineService.add_child(http)
	OnlineService.set("_http", http)
	OnlineService.set("_base", "https://capture.invalid")
	var auth: Object = OnlineService.get("_auth")
	auth.set("id_token", "capture-only")
	auth.set("_valid_until_usec", Time.get_ticks_usec() + 3_600_000_000)
	for flag: String in ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_RANKED_PLAY", "FEATURE_SEASONS",
			"FEATURE_GLOBAL_LEADERBOARDS"]:
		OnlineService.features[flag] = true
	for shot: Array in SHOTS:
		if not only.is_empty() and not only.has(shot[0]):
			continue
		TranslationServer.set_locale(shot[3])
		SaveService.store.language = shot[3]
		http.scenario = shot[2]
		var signed_out: bool = shot[2] == "signed_out"
		OnlineService.player = {} if signed_out else {"id": "capture-player", "username": "reflex_ace", "displayName": "Reflex Ace",
			"accountState": "linked"}
		OnlineService.state = OnlineService.State.ONLINE
		var screen: Control = (load(shot[1]) as PackedScene).instantiate() as Control
		add_child(screen)
		await _settle(30)
		match str(shot[4]):
			"rewards", "history":
				if screen.has_method("_set_page"):
					screen.call("_set_page", StringName(shot[4]))
				elif screen.has_method("_open_history"):
					screen.call("_open_history")
				elif screen.has_method("_set_tab"):
					screen.call("_set_tab", shot[4])
			"leagues":
				if screen.has_method("_show_leagues"):
					screen.call("_show_leagues")
		await _settle(30)
		await _image("%s%s" % [shot[0], "" if prefix == "after" else "_" + prefix])
		screen.free()
	get_tree().quit()


func _settle(frames: int = 12) -> void:
	for frame: int in range(frames):
		await get_tree().process_frame


func _image(name: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.save_png(_folder.path_join("%s.png" % name)) != OK:
		push_error("Screenshot could not be saved for %s" % name)

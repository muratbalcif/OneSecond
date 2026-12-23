extends Node

## Manual capture for the OS-35 report (needs a window, not headless):
## godot --path . res://tests/os35_capture.tscn -- /absolute/output/folder prefix [WxH] [name ...]
## Uses a throwaway save and in-memory progression; fixture values never reach the player's profile.

const MENU: String = "res://scenes/main_menu.tscn"
const PLAYER: Dictionary = {"id": "capture-player", "publicCode": "RR-CAPTURE", "username": "reflex_ace",
	"displayName": "Reflex Ace", "has_password": true, "accountState": "linked"}
## [file name, scenario, locale, signed in, online, optional banner reservation in logical px]
## The banner shot reserves the adaptive banner's slot only; the native ad view draws there on devices.
const SHOTS: Array[Array] = [
	["home", "reference", "en", false, true],
	["home_guest", "reference", "en", false, true],
	["home_authenticated", "reference", "en", true, true],
	["home_offline", "reference", "en", false, false],
	["home_new_player", "new", "en", false, true],
	["home_daily_completed", "completed", "en", false, true],
	["home_active_streak", "streak", "en", false, true],
	["home_en", "reference", "en", false, true],
	["home_tr", "reference", "tr", false, true],
	["home_banner_enabled", "reference", "en", false, true, 50],
	# Season reply and mission progress below are fixtures; the shot also shows the bell and the scrolled end.
	["home_live_tr", "live", "tr", true, true],
	["home_live_en", "live", "en", true, true],
	["home_live_end", "live", "tr", true, true],
	["home_remove_ads", "reference", "en", false, true, 0],
]

var _folder: String


func _ready() -> void:
	_run.call_deferred()


static func progression(scenario: String) -> Dictionary:
	if scenario == "new":
		return {"profile": {"display_name": "", "total_xp": 0, "current_daily_streak": 0}}
	var data: Dictionary = {"profile": {"display_name": "", "total_xp": 145, "total_successful_rounds": 7,
		"total_completed_runs": 12, "longest_correct_streak": 6, "current_daily_streak": 3}}
	if scenario == "streak":
		data["profile"]["current_daily_streak"] = 9
	return data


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
	for shot: Array in SHOTS:
		if not only.is_empty() and not only.has(shot[0]):
			continue
		DirAccess.remove_absolute(_folder.path_join("os35-capture.json"))
		SaveService.store = SaveStore.new(_folder.path_join("os35-capture.json"))
		SaveService.store.onboarding_complete = true
		SaveService.store.language = shot[2]
		TranslationServer.set_locale(shot[2])
		var data: Dictionary = progression(shot[1])
		ProgressionService.progression = PlayerProgression.new(data)
		if shot[1] != "new":
			var configuration: RunConfiguration = SceneRouter.preferred_configuration()
			SaveService.store.record_mode(configuration.mode_id, configuration.duration_ms, configuration.selected_category, 1420)
		if shot[1] == "completed":
			var today: String = ProgressionClock.day(ProgressionService.clock.now())
			ProgressionService.progression.data["reward_ledger"]["daily:%s:completion" % today] = true
		if shot[1] == "live":
			ProgressionService.progression.refresh(ProgressionService.clock.now())
			var items: Array = ProgressionService.progression.data["active_missions"]["daily"]["items"]
			items[0]["progress"] = items[0]["target"]
			items[0]["completed"] = true
			items[1]["progress"] = 1
		OnlineService.player = PLAYER.duplicate() if shot[3] else {}
		OnlineService.state = OnlineService.State.ONLINE if shot[4] else OnlineService.State.DEGRADED
		var screen: Control = (load(MENU) as PackedScene).instantiate() as Control
		add_child(screen)
		if shot.size() > 5:
			screen.call("_on_banner_reservation_changed", ArenaPremiumTheme.px(float(shot[5])))
		if shot[1] == "live":
			OnlineService.changed.disconnect(Callable(screen.find_child("HomeBody", true, false), "_refresh_season"))
			screen.find_child("HomeBody", true, false).call("_show_season", HomeView.season_copy(
				{"season_number": 4, "status": "ACTIVE", "remaining_ms": 1_050_000_000}))
			(screen.find_child("NotificationBell", true, false) as Control).show()
		if shot[0] == "home_live_end":
			await get_tree().process_frame
			await get_tree().process_frame
			(screen.find_child("HomeScroll", true, false) as ScrollContainer).scroll_vertical = 100000
		for frame: int in range(30):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(_folder.path_join("%s%s.png" % [shot[0], "" if prefix == "after" else "_" + prefix]))
		screen.free()
	DirAccess.remove_absolute(_folder.path_join("os35-capture.json"))
	get_tree().quit()

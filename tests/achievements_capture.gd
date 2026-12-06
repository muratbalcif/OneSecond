extends Node

## Manual capture of the Achievements screen (needs a window, not headless):
## godot --path . res://tests/achievements_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## Uses a throwaway progression (SAMPLE: 11 of 50 unlocked) plus a sheet of all 50 badges, unlocked and locked.

const PROGRESSION: String = "res://scenes/progression.tscn"
## Test-only progression: 11 unlocked across rarities, the rest partly progressed.
const SAMPLE: Dictionary = {
	"profile": {"display_name": "", "total_xp": 2400, "total_successful_rounds": 62, "total_completed_runs": 30,
		"longest_correct_streak": 12, "longest_daily_streak": 4, "completed_daily_challenges": 3,
		"completed_weekly_challenges": 1},
	"unlocked_achievements": {"ACH_001": 100, "ACH_002": 110, "ACH_003": 120, "ACH_004": 130, "ACH_011": 140,
		"ACH_012": 150, "ACH_016": 160, "ACH_021": 170, "ACH_031": 180, "ACH_036": 190, "ACH_046": 200},
}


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
	var path: String = folder.path_join("achievements-capture.json")
	DirAccess.remove_absolute(path)
	SaveService.store = SaveStore.new(path)
	SaveService.store.onboarding_complete = true
	ProgressionService.progression = PlayerProgression.new(SAMPLE.duplicate(true))
	await _shot(folder, "%s_achievements_%s.png" % [prefix, locale], func(_s: Node) -> void: pass)
	await _shot(folder, "%s_achievements_scrolled_%s.png" % [prefix, locale], func(_s: Node) -> void: pass, 1300)
	await _shot(folder, "%s_achievements_locked_%s.png" % [prefix, locale], func(s: Node) -> void: s.set("_state", 1))
	await _sheet(folder.path_join("%s_badges.png" % prefix))
	DirAccess.remove_absolute(path)
	get_tree().quit()


func _shot(folder: String, file: String, setup: Callable, scroll: int = 0) -> void:
	var screen := (load(PROGRESSION) as PackedScene).instantiate() as Control
	screen.set("page", &"achievements")
	setup.call(screen)
	add_child(screen)
	for frame: int in range(40):
		await get_tree().process_frame
	if scroll > 0:
		for node: Node in screen.find_children("*", "ScrollContainer", true, false):
			if (node as ScrollContainer).vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				(node as ScrollContainer).scroll_vertical = scroll
		for frame: int in range(10):
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(file))
	screen.free()


## All 50 badges: unlocked (rarity colour) row above locked (muted) row for each.
func _sheet(file: String) -> void:
	get_window().size = Vector2i(900, 1000)
	var back := ColorRect.new()
	back.color = Color("#0B1020")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var grid := GridContainer.new()
	grid.columns = 10
	grid.position = Vector2(20, 20)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	back.add_child(grid)
	var items: Array[Dictionary] = ProgressionService.progression.achievements()
	for block: int in range(5):
		for unlocked: bool in [true, false]:
			for index: int in range(block * 10, block * 10 + 10):
				var badge: PanelContainer = AchievementCard.badge(items[index], 28.0, unlocked)
				grid.add_child(badge)
	for frame: int in range(10):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
	back.free()

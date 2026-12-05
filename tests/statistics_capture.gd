extends Node

## Manual capture of the Statistics screen (needs a window, not headless):
## godot --path . res://tests/statistics_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## Writes <prefix>_statistics_empty_<locale>.png (fresh profile) and <prefix>_statistics_<locale>.png (a few real
## runs recorded through the store API) plus a scrolled view. Throwaway save; the player's profile is untouched.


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
	var path: String = folder.path_join("stats-capture.json")
	DirAccess.remove_absolute(path)
	SaveService.store = SaveStore.new(path)
	SaveService.store.onboarding_complete = true
	SaveService.store.round_duration_ms = 2000
	await _shot(folder.path_join("%s_statistics_empty_%s.png" % [prefix, locale]))
	for score: int in [6, 4, 1]:
		var summary := RunPerformance.new()
		summary.mode_id = &"classic"
		summary.successful_rounds = score
		summary.failed_rounds = 1
		summary.highest_difficulty = 2
		summary.longest_streak = score
		summary.reaction_count = 3
		summary.reaction_total_usec = 1320000
		summary.best_reaction_usec = 312000
		SaveService.record_score(score, 2000)
		SaveService.record_completed_run(summary, 2000, false)
	SaveService.record_score(3, 1000)
	SaveService.store.record_mode(&"survival", 2000, &"", 12)
	await _shot(folder.path_join("%s_statistics_%s.png" % [prefix, locale]))
	await _shot(folder.path_join("%s_statistics_scrolled_%s.png" % [prefix, locale]), true)
	DirAccess.remove_absolute(path)
	get_tree().quit()


func _shot(file: String, scrolled: bool = false) -> void:
	var screen := (load("res://scenes/statistics.tscn") as PackedScene).instantiate() as Control
	add_child(screen)
	for frame: int in range(20):
		await get_tree().process_frame
	if scrolled:
		for node: Node in screen.find_children("*", "ScrollContainer", true, false):
			(node as ScrollContainer).scroll_vertical = 100000
		for frame: int in range(10):
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
	screen.free()

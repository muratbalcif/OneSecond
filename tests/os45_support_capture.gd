extends Node

## Manual capture of the OS-45 Support Center pages (needs a window, not headless):
## godot --path . res://tests/os45_support_capture.tscn -- /absolute/output/folder [WxH] [locale]
## The API base points at an unreachable local port, so My Requests shows its offline state.

const SETTINGS: String = "res://scenes/settings.tscn"
const PAGES: Array[StringName] = [&"hub", &"help", &"contact", &"tickets", &"privacy", &"data_collection", &"about"]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	var window_size := Vector2i(390, 844)
	if args.size() > 1 and "x" in args[1]:
		var parts: PackedStringArray = args[1].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var locale: String = args[2] if args.size() > 2 else "en"
	get_window().size = window_size
	TranslationServer.set_locale(locale)
	OnlineService.set("_base", "http://127.0.0.1:9")
	for flag: String in ["FEATURE_ONLINE_AUTH"]:
		OnlineService.features[flag] = true
	OnlineService.player = {"id": "capture-player", "username": "reflex_ace"}
	for page: StringName in PAGES:
		var screen := (load(SETTINGS) as PackedScene).instantiate() as Control
		screen.set("page", page)
		add_child(screen)
		for frame: int in range(60):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].path_join("os45_%s_%s.png" % [page, locale]))
		screen.free()
	get_tree().quit()

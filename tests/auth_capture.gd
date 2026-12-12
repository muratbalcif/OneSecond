extends Node

## Manual capture of the auth pages (needs a window, not headless):
## godot --path . res://tests/auth_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## The API base points at an unreachable local port; flags are set locally for the capture only.

const AUTH: String = "res://scenes/auth.tscn"
const PAGES: Array[StringName] = [&"sign_in", &"register", &"reset"]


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
	for flag: String in ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_ACCOUNT_RECOVERY", "FEATURE_RECOVERY_EMAIL"]:
		OnlineService.features[flag] = true
	for page: StringName in PAGES:
		var screen := (load(AUTH) as PackedScene).instantiate() as Control
		screen.set("page", page)
		add_child(screen)
		for frame: int in range(40):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("%s_%s_%s.png" % [prefix, page, locale]))
		screen.free()
	get_tree().quit()

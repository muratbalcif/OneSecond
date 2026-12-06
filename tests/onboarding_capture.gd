extends Node

## Manual capture of the onboarding steps (needs a window, not headless):
## godot --path . res://tests/onboarding_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## Uses a throwaway save that has not finished onboarding; the player's own profile is never touched.

const TUTORIAL: String = "res://scenes/tutorial.tscn"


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
	var path: String = folder.path_join("onboarding-capture.json")
	for spec: Array in [[0, 0, "1_welcome"], [1, 0, "2_tutorial_color"], [1, 1, "2_tutorial_shape"],
			[1, 2, "2_tutorial_reaction"], [2, 0, "3_speed"], [3, 0, "4_reward"]]:
		DirAccess.remove_absolute(path)
		SaveService.store = SaveStore.new(path)
		SaveService.store.onboarding_step = spec[0]
		var screen := (load(TUTORIAL) as PackedScene).instantiate() as Control
		screen.set("_challenge_index", spec[1])
		add_child(screen)
		if spec[1] > 0:
			screen.call("_show_step", false)
		for frame: int in range(70):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("%s_%s_%s.png" % [prefix, spec[2], locale]))
		screen.free()
	DirAccess.remove_absolute(path)
	get_tree().quit()

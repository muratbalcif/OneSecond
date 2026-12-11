extends Node

## App Store screenshots (needs a window, not headless):
## godot --path . res://tests/store_capture.tscn -- /absolute/output/folder [locale]
## Renders each scene in a 1290x2796 SubViewport (6.9" iPhone) with the game's 1080-wide canvas scaling.

const SIZE := Vector2i(1290, 2796)
const SHOTS: Array[Array] = [
	["01_home", "res://scenes/main_menu.tscn"],
	["02_gameplay", "res://scenes/gameplay.tscn"],
	["03_modes", "res://scenes/mode_selection.tscn"],
	["04_arena", "res://scenes/competition.tscn"],
	["05_ai_battle", "res://scenes/ai_battle.tscn"],
	["06_missions", "res://scenes/progression.tscn"],
	["07_customize", "res://scenes/cosmetic_shop.tscn"], # Customize page: the shop page shows discounts, which Apple disallows
]
## Extra random minigames (game_1.png ...) for the wide creative assets; pick the best by eye.
const GAME_SHOTS: int = 10


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var folder: String = args[0]
	if args.size() > 1:
		TranslationServer.set_locale(args[1])
	DirAccess.make_dir_recursive_absolute(folder)
	var wordmark := Image.new()
	wordmark.load_svg_from_string(FileAccess.get_file_as_string("res://assets/branding/wordmark.svg"), 5.0)
	wordmark.save_png(folder.path_join("wordmark.png"))
	var shots: Array[Array] = SHOTS.duplicate()
	for index: int in GAME_SHOTS:
		shots.append(["game_%d" % (index + 1), "res://scenes/gameplay.tscn"])
	for shot: Array in shots:
		var viewport := SubViewport.new()
		viewport.size = SIZE
		viewport.size_2d_override = Vector2i(1080, roundi(SIZE.y * 1080.0 / SIZE.x))
		viewport.size_2d_override_stretch = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(viewport)
		var scene: Node = (load(shot[1]) as PackedScene).instantiate()
		if shot[0] == "07_customize":
			scene.set("page", &"customization")
		viewport.add_child(scene)
		await get_tree().create_timer(1.7 if str(shot[0]).begins_with("game_") else 2.5).timeout
		var image: Image = viewport.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8) # App Store rejects alpha
		image.save_png(folder.path_join("%s.png" % shot[0]))
		print("saved ", shot[0])
		viewport.queue_free()
		await get_tree().process_frame
	print("capture done")
	get_tree().quit()

extends Node

## Manual capture of Game Modes, the six Mode Detail screens and the Pause modal (needs a window, not headless):
## godot --path . res://tests/game_modes_capture.tscn -- /absolute/output/folder [WxH] [locale] [prefix]
## Throwaway save with a few real recorded runs; nothing touches the player's profile.

const MODES: Array[StringName] = [&"classic", &"survival", &"marathon", &"zen", &"extreme", &"category_master"]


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
	DirAccess.remove_absolute(folder.path_join("modes-capture.json"))
	SaveService.store = SaveStore.new(folder.path_join("modes-capture.json"))
	SaveService.store.onboarding_complete = true
	SaveService.store.round_duration_ms = 2000
	TranslationServer.set_locale(locale)
	SaveService.store.language = locale
	_seed_records()
	await _shot("res://scenes/mode_selection.tscn", folder.path_join("%s_game_modes_%s.png" % [prefix, locale]))
	for mode: StringName in MODES:
		await _shot("res://scenes/mode_configuration.tscn", folder.path_join("%s_detail_%s_%s.png" % [prefix, mode, locale]),
			func(screen: Control) -> void: screen.set("mode_id", mode))
	await _pause_shot(folder.path_join("%s_pause_%s.png" % [prefix, locale]))
	DirAccess.remove_absolute(folder.path_join("modes-capture.json"))
	get_tree().quit()


## Real records through the store API so best score, games and average are not invented by the screen.
func _seed_records() -> void:
	var store: SaveStore = SaveService.store
	for score: int in [24, 18, 9]:
		store.record_mode(&"classic", 2000, &"", score)
		_run_row(&"classic", 2000, score)
	for score: int in [168, 90, 24]:
		store.record_mode(&"survival", 2000, &"", score)
		_run_row(&"survival", 2000, score)
	store.record_mode(&"marathon", 2000, &"", 41)
	_run_row(&"marathon", 2000, 41)
	store.record_mode(&"extreme", 1000, &"", 37)
	_run_row(&"extreme", 1000, 37)


func _run_row(mode: StringName, duration: int, score: int) -> void:
	var summary := RunPerformance.new()
	summary.mode_id = mode
	summary.successful_rounds = score
	summary.failed_rounds = 1
	SaveService.store.record_run(summary, duration, false)


func _shot(path: String, file: String, setup: Callable = Callable()) -> void:
	var screen := (load(path) as PackedScene).instantiate() as Control
	if setup.is_valid():
		setup.call(screen)
	add_child(screen)
	for frame: int in range(40):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
	screen.free()


func _pause_shot(file: String) -> void:
	var screen := (load("res://scenes/gameplay.tscn") as PackedScene).instantiate() as Control
	screen.set("run_configuration", ModePresentation.configured_run(&"classic", 2000, &"", 0))
	add_child(screen)
	for frame: int in range(30):
		await get_tree().process_frame
	var controller: GameController = screen.get("controller")
	controller.pause_round()
	for frame: int in range(30):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
	screen.free()

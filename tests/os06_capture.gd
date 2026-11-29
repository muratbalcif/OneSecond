extends Node

var _screen: Control
var _folder: String


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	_folder = args[0]
	SaveService.store = SaveStore.new(_folder.path_join("capture-profile.json"))
	SaveService.store.onboarding_complete = true
	SaveService.store.round_duration_ms = 3000
	SaveService.store.set_best_for_duration(1000, 18)
	SaveService.store.set_best_for_duration(2000, 27)
	SaveService.store.set_best_for_duration(3000, 32)
	var results := RunPerformance.new()
	results.highest_difficulty = 4
	results.longest_streak = 32
	results.successful_rounds = 32
	results.average_reaction_ms = 284
	results.reaction_count = 24
	results.best_reaction_usec = 196000
	results.reaction_total_usec = 6816000
	SaveService.store.statistics.record(3000, results)
	var analyzer := PerformanceAnalyzer.new()
	for category: StringName in [&"reaction", &"reflex", &"logic"]:
		for index: int in range(4):
			var round_result := RoundPerformance.new()
			round_result.id = &"capture_example"
			round_result.category = category
			round_result.duration_ms = 3000
			round_result.success = index < 3 or category == &"reaction"
			round_result.reaction_usec = 280000 if round_result.success else -1
			analyzer.record(round_result)
	SaveService.store.local_performance = analyzer.export_profiles()

	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		SaveService.store.language = locale
		get_window().size = Vector2i(405, 720) if locale == "en" else Vector2i(390, 844)
		var splash := _load_screen("bootstrap")
		splash.set("route_when_ready", false)
		await _capture(splash, locale, "01-splash")
		await _capture(_load_screen("main_menu"), locale, "02-menu-duration")
		await _capture(_load_screen("tutorial"), locale, "03-tutorial")

		var gameplay := _load_screen("gameplay")
		await _capture(gameplay, locale, "04-countdown")
		var controller := gameplay.get("controller") as GameController
		controller.set_process(false)
		controller._phase_timer.start(0)
		controller._process(0.0)
		await _image(locale, "05-gameplay")
		controller.pause_round()
		await _image(locale, "06-pause")

		var result := _load_screen("game_over") as MenuScreen
		result.run_configuration = RunConfiguration.new(3000)
		result.run_performance = results
		result.run_score = 30
		result.previous_best = 32
		result.failure_reason = &"ROUND_TIMEOUT"
		await _capture(result, locale, "07-game-over")
		result = _load_screen("game_over") as MenuScreen
		result.run_configuration = RunConfiguration.new(3000)
		result.run_performance = results
		result.run_score = 32
		result.previous_best = 27
		result.failure_reason = &"ROUND_TIMEOUT"
		# Show the final banner rather than a mid-fade frame in the contact sheet.
		SaveService.store.reduced_motion = true
		await _capture(result, locale, "08-new-record")
		SaveService.store.reduced_motion = false
		await _capture(_load_screen("statistics"), locale, "09-statistics")
		await _capture(_load_screen("settings"), locale, "10-settings")
	_screen.free()
	get_tree().quit()


func _load_screen(name: String) -> Control:
	return (load("res://scenes/%s.tscn" % name) as PackedScene).instantiate() as Control


func _capture(screen: Control, locale: String, name: String) -> void:
	if is_instance_valid(_screen):
		_screen.free()
	_screen = screen
	add_child(_screen)
	await _image(locale, name)


func _image(locale: String, name: String) -> void:
	for frame: int in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var result: Error = image.save_png(_folder.path_join("%s-%s.png" % [locale, name]))
	if result != OK:
		push_error("Screenshot could not be saved for %s" % name)
		get_tree().quit(result)

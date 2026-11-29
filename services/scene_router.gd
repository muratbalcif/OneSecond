extends Node

const GAMEPLAY_PATH: String = "res://scenes/gameplay.tscn"

var _pending: bool = false


func menu() -> void:
	_request("res://scenes/main_menu.tscn")


func play(configuration: RunConfiguration = null) -> void:
	var requested: RunConfiguration = configuration
	if requested == null:
		requested = RunConfiguration.new(
			SaveService.store.round_duration_ms,
			not SettingsService.one_handed,
			SettingsService.adaptive_practice,
		)
	_request(GAMEPLAY_PATH, 0, &"", requested)


func statistics() -> void:
	_request("res://scenes/statistics.tscn")


func tutorial() -> void:
	_request("res://scenes/tutorial.tscn")


func settings() -> void:
	_request("res://scenes/settings.tscn")


func game_over(score: int, reason: StringName, configuration: RunConfiguration = null,
		performance: RunPerformance = null, previous_best: int = -1, result_token: int = 0) -> void:
	_request("res://scenes/game_over.tscn", score, reason, configuration, performance, previous_best, result_token)


func _request(path: String, score: int = 0, reason: StringName = &"",
		configuration: RunConfiguration = null, performance: RunPerformance = null, previous_best: int = -1, result_token: int = 0) -> void:
	if _pending:
		return
	_pending = true
	_change.call_deferred(path, score, reason, configuration, performance, previous_best, result_token)


func _change(path: String, score: int, reason: StringName, configuration: RunConfiguration,
		performance: RunPerformance, previous_best: int, result_token: int) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		_pending = false
		push_error("Could not load scene %s" % path)
		return
	var scene: Node = packed.instantiate()
	var screen := scene as MenuScreen
	if screen != null:
		screen.run_score = score
		screen.failure_reason = reason
		screen.run_configuration = configuration
		screen.run_performance = performance
		screen.previous_best = previous_best
		screen.result_token = result_token
	elif path == GAMEPLAY_PATH:
		scene.set("run_configuration", configuration)
	if scene is Control:
		scene.ready.connect(_present_scene.bind(scene, path), CONNECT_ONE_SHOT)
	var previous := get_tree().current_scene as Control
	if previous != null:
		TransitionController.cancel(previous)
		ButtonFeedback.cancel_tree(previous)
	var error: Error = get_tree().change_scene_to_node(scene)
	if error != OK:
		scene.free()
		push_error("Could not open scene %s: %s" % [path, error_string(error)])
	_pending = false


func _present_scene(screen: Control, path: String) -> void:
	ButtonFeedback.attach_tree(screen, FeedbackService.ui_click, _reduced_motion)
	TransitionController.enter(screen, SettingsService.reduced_motion or SaveService.store.effect_intensity == 0,
		path != GAMEPLAY_PATH)
	match path:
		GAMEPLAY_PATH: AudioService.set_music_state(&"gameplay")
		"res://scenes/game_over.tscn": AudioService.set_music_state(&"game_over")
		_: AudioService.set_music_state(&"menu")


func _reduced_motion() -> bool:
	return SettingsService.reduced_motion or SaveService.store.effect_intensity == 0

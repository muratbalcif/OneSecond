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


func settings() -> void:
	_request("res://scenes/settings.tscn")


func game_over(score: int, reason: StringName, configuration: RunConfiguration = null,
		performance: RunPerformance = null) -> void:
	_request("res://scenes/game_over.tscn", score, reason, configuration, performance)


func _request(path: String, score: int = 0, reason: StringName = &"",
		configuration: RunConfiguration = null, performance: RunPerformance = null) -> void:
	if _pending:
		return
	_pending = true
	_change.call_deferred(path, score, reason, configuration, performance)


func _change(path: String, score: int, reason: StringName, configuration: RunConfiguration,
		performance: RunPerformance) -> void:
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
	elif path == GAMEPLAY_PATH:
		scene.set("run_configuration", configuration)
	var error: Error = get_tree().change_scene_to_node(scene)
	if error != OK:
		scene.free()
		push_error("Could not open scene %s: %s" % [path, error_string(error)])
	_pending = false

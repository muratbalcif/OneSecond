extends Node

var _pending: bool = false


func menu() -> void:
	_request("res://scenes/main_menu.tscn")


func play() -> void:
	_request("res://scenes/gameplay.tscn")


func settings() -> void:
	_request("res://scenes/settings.tscn")


func game_over(score: int, reason: StringName) -> void:
	_request("res://scenes/game_over.tscn", score, reason)


func _request(path: String, score: int = 0, reason: StringName = &"") -> void:
	if _pending:
		return
	_pending = true
	_change.call_deferred(path, score, reason)


func _change(path: String, score: int, reason: StringName) -> void:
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
	var error: Error = get_tree().change_scene_to_node(scene)
	if error != OK:
		scene.free()
		push_error("Could not open scene %s: %s" % [path, error_string(error)])
	_pending = false

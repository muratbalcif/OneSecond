extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var script: Script = load("res://ui/gameplay/circular_timer.gd")
	if script == null:
		quit(1)
		return
	var timer: Control = script.new()
	root.add_child(timer)
	timer.call("display", 1000, 501, GameState.Phase.PLAYING)
	var valid: bool = timer.get("band") == 0
	timer.call("display", 1000, 500, GameState.Phase.PLAYING)
	valid = valid and timer.get("band") == 1
	timer.call("display", 1000, 200, GameState.Phase.PLAYING)
	valid = valid and timer.get("band") == 1
	timer.call("display", 1000, 199, GameState.Phase.PLAYING)
	valid = valid and timer.get("band") == 2
	timer.call("display", 1000, 199, GameState.Phase.PAUSED)
	valid = valid and timer.get("value") == 199 and not timer.get("pulsing")
	print("Circular timer boundaries and paused state: ", valid)
	quit(0 if valid else 1)

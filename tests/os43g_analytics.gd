extends SceneTree

const Analytics = preload("res://services/online/analytics_queue.gd")
var failures: int


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var queue := Analytics.new()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var fixture: String = args[0] if not args.is_empty() else OS.get_temp_dir()
	queue.setup(fixture.path_join("os43g_test_analytics.json"), "desktop", "1.0.7", [&"tap_target"])
	queue.purge(true)
	queue.set_available(true)
	queue.bind_owner("fixture:test".sha256_text())
	queue.set_consent(true)
	queue.foreground(true, 100)
	queue.track("minigame_outcome", {"mode":"classic","game":"tap_target","difficulty":2,"outcome":"success","reaction_ms":155})
	queue.track("activity", {"password":"must not be retained"})
	queue.foreground(false, 600)
	var batch: Array[Dictionary] = queue.batch()
	_check(batch.size() == 3, "foreground lifecycle and strict fields")
	_check(int(batch.back().get("duration_ms", 0)) == 500, "uses monotonic active duration")
	_check(queue.save(), "bounded queue persists to disk")
	var reload := Analytics.new()
	reload.setup(queue.path, "desktop", "1.0.7", [&"tap_target"])
	reload.set_available(true)
	reload.bind_owner("fixture:test".sha256_text())
	_check(reload.batch() == batch, "offline restore preserves event IDs and body")
	reload.acknowledge(batch)
	_check(reload.batch().is_empty(), "acknowledged replay drains exactly the sent batch")
	reload.set_consent(false)
	_check(not FileAccess.file_exists(queue.path), "revoking consent clears persisted telemetry")
	queue.purge(true)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	print(("PASS " if condition else "FAIL ") + message)
	if not condition:
		failures += 1

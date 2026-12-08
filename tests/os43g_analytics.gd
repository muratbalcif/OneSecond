extends SceneTree

const Queue = preload("res://services/online/analytics_queue.gd")
const Uploader = preload("res://services/online/analytics_uploader.gd")
const OWNER: String = "analytics:fixture"
var failures: int
var checks: int
var _path: String


class FixtureHttp extends OnlineHttp:
	var method_seen: HTTPClient.Method
	var endpoint: String
	var authenticated: bool
	var body_seen: Dictionary

	func send(url: String, method: HTTPClient.Method, headers: PackedStringArray = [],
			body: String = "", _retry_safe: bool = false) -> Reply:
		method_seen = method
		endpoint = url
		authenticated = "Authorization: Bearer fixture-session" in headers
		body_seen = JSON.parse_string(body)
		var reply := Reply.new()
		reply.status = 201
		reply.data = {"version":1,"accepted":body_seen["events"].size(),"duplicates":0}
		reply.code = ""
		return reply


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var fixture: String = args[0] if not args.is_empty() else OS.get_temp_dir()
	_path = fixture.path_join("os43g_analytics_%d.json" % OS.get_process_id())
	_lifecycle_and_persistence()
	await _upload_and_isolation()
	await _online_transport()
	_capacity_and_perf()
	await _diagnostics()
	print("OS-43G.2 Analytics: %d checks, %d failures" % [checks, failures])
	quit(failures)


func _queue() -> Queue:
	var queue := Queue.new()
	queue.setup(_path, "desktop", "1.0.7", [&"tap_target"])
	queue.set_available(true)
	return queue


func _lifecycle_and_persistence() -> void:
	var queue := _queue()
	queue.purge(true)
	queue.bind_owner(OWNER.sha256_text())
	queue.foreground(true, 100)
	_check(queue.size() == 0, "collection defaults to off")
	queue.set_consent(true)
	queue.foreground(true, 100)
	queue.foreground(true, 101)
	queue.track("minigame_outcome", {"mode":"classic","game":"tap_target","difficulty":2,"outcome":"success","reaction_ms":155})
	queue.track("activity", {"password":"must not be retained"})
	queue.track("purchase", {"stage":"checkout_started","receipt":"private"})
	queue.track("game_start", {"mode":"unsupported_mode"})
	queue.foreground(false, 600)
	queue.foreground(false, 601)
	var batch: Array[Dictionary] = queue.batch()
	_check(batch.size() == 3, "foreground transitions are idempotent and extra fields are rejected")
	_check(int(batch.back().get("duration_ms", 0)) == 500, "sessions measure monotonic active duration")
	_check(batch[0]["session_id"] == batch[2]["session_id"], "foreground and background share one session ID")
	_check(queue.save(), "bounded queue persists to disk")
	var reload := _queue()
	_check(not reload.can_send(), "restored queue waits for authenticated account binding")
	reload.bind_owner(OWNER.sha256_text())
	_check(reload.batch() == batch, "offline restore preserves event IDs, payload, and numeric types")
	reload.acknowledge(batch)
	_check(reload.batch().is_empty(), "acknowledged replay drains exactly the sent batch")
	reload.track("game_start", {"mode":"classic","config_version":4})
	reload.track("game_start", {"mode":"classic","config_version":-1})
	reload.track("game_end", {"mode":"classic","outcome":"completed","config_version":4})
	var starts: Array[Dictionary] = reload.batch()
	_check(starts.size() == 1 and int(starts[0]["config_version"]) == 4,
		"game_start reports the applied minigames config version; invalid or misplaced versions are dropped")
	reload.acknowledge(starts)
	reload.set_consent(false)
	_check(not FileAccess.file_exists(_path), "revoking consent clears persisted telemetry")
	queue.purge(true)


func _upload_and_isolation() -> void:
	var transport: Dictionary = {"calls":[],"answer":0,"idle":false,"allowed_after_wait":true,"revoke":false}
	var uploader := Uploader.new()
	root.add_child(uploader)
	uploader.setup(_path, "desktop", "1.0.7", [&"tap_target"],
		func(body: Dictionary, allowed: Callable) -> OnlineHttp.Reply:
			transport["calls"].append(body.duplicate(true))
			if transport["revoke"]:
				uploader.set_consent(false)
			await process_frame
			transport["allowed_after_wait"] = allowed.call()
			var reply := OnlineHttp.Reply.new()
			reply.status = int(transport["answer"])
			if reply.status == 201:
				reply.code = ""
				reply.data = {"version":1,"accepted":0,"duplicates":body["events"].size()}
			return reply,
		func() -> bool: return transport["idle"])
	uploader.update_account("", true)
	uploader.set_consent(true)
	uploader.queue.track("onboarding", {"stage":"started"})
	await uploader._tick()
	_check(transport["calls"].is_empty() and uploader.queue.size() == 2,
		"consented onboarding is local until a player is bound")
	uploader.update_account(OWNER.sha256_text(), true)
	await uploader._tick()
	_check(transport["calls"].is_empty(), "active gameplay defers serialization and network")
	transport["idle"] = true
	await uploader._tick()
	_check(transport["calls"].size() == 1 and uploader.queue.size() == 2, "offline replies leave the batch in the queue")
	await uploader._tick()
	_check(transport["calls"].size() == 1, "retry delay prevents a request burst")
	uploader._next_ms = 0
	transport["answer"] = 201
	await uploader._tick()
	_check(transport["calls"][0] == transport["calls"][1], "retry sends the same body and event IDs")
	_check(uploader.queue.size() == 0, "server duplicate acknowledgment removes the retried events")
	uploader.queue.track("activity")
	uploader.update_account("fixture:other".sha256_text(), true)
	_check(uploader.queue.size() == 0 and not uploader.queue.consent, "account switch clears unsent events and consent")
	uploader.set_consent(true)
	uploader.queue.track("activity")
	transport["revoke"] = true
	uploader._next_ms = 0
	await uploader._tick()
	_check(not transport["allowed_after_wait"] and uploader.queue.size() == 0,
		"revocation invalidates an in-flight authorization and ignores stale acknowledgment")
	uploader.suspend()
	_check(not FileAccess.file_exists(_path), "account purge removes the queue file")
	uploader.queue_free()
	await process_frame


func _online_transport() -> void:
	var online: Node = root.get_node("OnlineService")
	var previous: Array = [online._http,online._base,online.player,online.state,
		online._auth.id_token,online._auth._valid_until_usec]
	var fixture := FixtureHttp.new()
	root.add_child(fixture)
	online._http = fixture
	online._base = "https://analytics-fixture.test"
	online.player = {"id":"fixture-player"}
	online.state = online.State.DEGRADED
	online._auth.id_token = "fixture-session"
	online._auth._valid_until_usec = Time.get_ticks_usec() + 60_000_000
	var queue := _queue()
	queue.set_consent(true)
	queue.track("activity")
	var batch: Dictionary = {"version":1,"events":queue.batch()}
	var reply: OnlineHttp.Reply = await online._send_analytics(batch, func() -> bool: return true)
	_check(reply.ok() and fixture.method_seen == HTTPClient.METHOD_POST and
		fixture.endpoint == "https://analytics-fixture.test/api/v1/analytics/events",
		"OnlineService posts to the versioned analytics endpoint")
	_check(fixture.authenticated and not JSON.stringify(fixture.body_seen).contains("fixture-session"),
		"existing authentication stays in request headers")
	_check(online.state == online.State.DEGRADED, "telemetry does not change gameplay connectivity state")
	online._http = previous[0]
	online._base = previous[1]
	online.player = previous[2]
	online.state = previous[3]
	online._auth.id_token = previous[4]
	online._auth._valid_until_usec = previous[5]
	fixture.queue_free()


func _capacity_and_perf() -> void:
	var queue := _queue()
	queue.bind_owner(OWNER.sha256_text())
	queue.set_consent(true)
	queue.foreground(true)
	var input: Dictionary = {"mode":"classic","game":"tap_target","difficulty":2,"outcome":"success","reaction_ms":180}
	var memory_baseline: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var samples: Array[int] = []
	for i: int in range(3000):
		var start: int = Time.get_ticks_usec()
		queue.track("minigame_outcome", input)
		samples.append(Time.get_ticks_usec()-start)
	samples.sort()
	var p95: int = samples[2849]
	print("Analytics enqueue p95: %d µs (3000 events)" % p95)
	var memory_delta: float = Performance.get_monitor(Performance.MEMORY_STATIC) - memory_baseline
	print("Analytics benchmark static-memory change: %+.1f KiB" % (memory_delta / 1024.0))
	_check(p95 < 1000, "hot-path enqueue remains below one millisecond at p95")
	_check(queue.size() == Queue.MAX_EVENTS and queue.dropped > 0, "backlog remains bounded under sustained capture")
	_check(queue.batch().size() <= Queue.MAX_BATCH, "batch remains within the event-count contract")
	_check(JSON.stringify({"version":1,"events":queue.batch()}).to_utf8_buffer().size() < 32768, "batch fits request byte limit")
	_check(queue.save(), "full backlog fits the offline file budget")
	var file := FileAccess.open(_path, FileAccess.READ)
	_check(file != null and file.get_length() <= Queue.MAX_FILE_BYTES, "persisted backlog stays within the byte cap")
	if file != null:
		file.close()
	queue.purge(true)


func _diagnostics() -> void:
	var settings := (load("res://scenes/settings.tscn") as PackedScene).instantiate() as Control
	settings.set("page", &"analytics")
	root.add_child(settings)
	await process_frame
	_check(settings.get("page") == &"analytics", "debug Settings can build analytics diagnostics")
	settings.call("handle_back")
	_check(settings.get("page") == &"about", "analytics diagnostics links back to About")
	settings.queue_free()


func _check(condition: bool, message: String) -> void:
	checks += 1
	print(("PASS " if condition else "FAIL ") + message)
	if not condition:
		failures += 1

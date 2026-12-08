extends Node

const Queue = preload("res://services/online/analytics_queue.gd")
const CADENCE_MS: int = 12000
const MAX_BACKOFF_MS: int = 300000

var queue := Queue.new()
var _send: Callable
var _idle: Callable
var _foreground: bool = true
var _sending: bool = false
var _generation: int = 0
var _next_ms: int = 0
var _failures: int = 0
var _limit: int = Queue.MAX_BATCH
var _last_ack: int = 0
var _last_status: String = "OS43G2_IDLE"


func setup(path: String, platform: String, version: String, games: Array[StringName],
		send: Callable, idle: Callable) -> void:
	_send = send
	_idle = idle
	queue.setup(path, platform, version, games)
	var timer := Timer.new()
	timer.wait_time = 12.0
	timer.ignore_time_scale = true
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.timeout.connect(_tick)
	add_child(timer)
	timer.start()


func suspend() -> void:
	_generation += 1
	_reset_delivery()
	queue.purge(true)


func update_account(owner: String, available: bool) -> void:
	if not owner.is_empty() and queue.owner != owner:
		_generation += 1
		_reset_delivery()
	queue.bind_owner(owner)
	queue.set_available(available)
	queue.foreground(_foreground)
	if queue.changed and not _sending:
		call_deferred("_tick")


func set_consent(value: bool) -> void:
	_generation += 1
	_reset_delivery()
	queue.set_consent(value)
	queue.foreground(_foreground)
	queue.save()
	if value:
		call_deferred("_tick")


func _reset_delivery() -> void:
	_failures = 0
	_limit = Queue.MAX_BATCH
	_next_ms = 0
	_last_ack = 0
	_last_status = "OS43G2_IDLE"


func foreground(active: bool) -> void:
	if active == _foreground:
		return
	_foreground = active
	queue.foreground(active)
	if active:
		call_deferred("_tick")
	else:
		_checkpoint_background.call_deferred()


func _checkpoint_background() -> void:
	if not _foreground:
		queue.save()


func _exit_tree() -> void:
	queue.foreground(false)
	queue.save()


func _tick() -> void:
	if not _foreground or not (_idle.is_valid() and bool(_idle.call())):
		return
	queue.save()
	if not queue.can_send() or _sending or Time.get_ticks_msec() < _next_ms or queue.size() == 0:
		return
	var events: Array[Dictionary] = queue.batch(_limit)
	if events.is_empty():
		return
	_sending = true
	var generation: int = _generation
	var may_send := func() -> bool:
		return generation == _generation and _foreground and queue.can_send() and bool(_idle.call())
	var reply: OnlineHttp.Reply = await _send.call({"version":1, "events":events}, may_send)
	_sending = false
	if generation != _generation:
		return
	var now: int = Time.get_ticks_msec()
	_next_ms = now + CADENCE_MS
	if _valid_ack(reply, events.size()):
		queue.acknowledge(events)
		_last_ack = int(Time.get_unix_time_from_system())
		_last_status = "OS43G2_ACKNOWLEDGED"
		_failures = 0
		if queue.size() == 0:
			_limit = Queue.MAX_BATCH
	elif reply.status == 413 or reply.status == 400 and reply.code == "ANALYTICS_INVALID":
		_last_status = "OS43G2_REJECTED"
		if events.size() > 1:
			_limit = maxi(1, floori(events.size() / 2.0))
		else:
			queue.acknowledge(events)
			queue.dropped += 1
	else:
		_failures = mini(5, _failures + 1)
		var interval: int = mini(MAX_BACKOFF_MS, CADENCE_MS * (1 << _failures))
		_next_ms = now + (MAX_BACKOFF_MS if reply.status in [401, 403, 404] else interval)
		_last_status = "OS43G2_RETRY"
	if bool(_idle.call()) or not _foreground:
		queue.save()


func diagnostics() -> Dictionary:
	if not OS.is_debug_build():
		return {}
	return {"enabled":queue.consent,"available":queue.available,"queued":queue.size(),"dropped":queue.dropped,
		"last_ack":_last_ack,"status":_last_status,
		"retry_seconds":ceili(float(maxi(0,_next_ms-Time.get_ticks_msec()))/1000.0)}


static func _valid_ack(reply: OnlineHttp.Reply, count: int) -> bool:
	if not reply.ok() or not reply.data is Dictionary or reply.data.get("version") != 1:
		return false
	var accepted: Variant = reply.data.get("accepted")
	var duplicates: Variant = reply.data.get("duplicates")
	return Queue._integer(accepted,0,count) and Queue._integer(duplicates,0,count) and int(accepted) + int(duplicates) == count

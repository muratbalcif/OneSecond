class_name RoundController
extends RefCounted

signal resolved(round_id: int, success: bool, reason: StringName)

var timer: RoundTimer
var mini_game: BaseMiniGame
var _id: int = 0
var _accepting: bool = false
var _dispatching_active: bool = false
var _previous_process_mode: Node.ProcessMode


func _init(clock: RoundTimer = RoundTimer.new()) -> void:
	timer = clock


func prepare(context: MiniGameContext, host: Control) -> bool:
	var instance: Node = context.definition.scene.instantiate()
	mini_game = instance as BaseMiniGame
	if mini_game == null:
		instance.free()
		return false
	_id = context.round_id
	context.bind_elapsed_clock(timer.elapsed_usec)
	mini_game.configure(context)
	mini_game.completed.connect(_on_completed.bind(_id))
	mini_game.failed.connect(_on_failed.bind(_id))
	host.add_child(mini_game)
	if not mini_game.prepare():
		return false
	mini_game.begin_preview()
	return true


func start() -> void:
	mini_game.start()
	timer.start(mini_game.context.definition.time_limit_ms)
	_accepting = true


func poll() -> void:
	if not _accepting:
		return
	# A scheduled outcome strictly before the deadline still applies after a slow frame.
	var elapsed: int = timer.elapsed_usec()
	var duration: int = timer.duration_usec()
	_dispatching_active = true
	mini_game.advance_active(mini(elapsed, maxi(0, duration - 1)))
	_dispatching_active = false
	if _accepting and elapsed >= duration:
		_resolve_deadline()


func submit_input(input: InputEvent) -> void:
	poll()
	if _accepting and input.device != InputEvent.DEVICE_ID_EMULATION:
		_dispatching_active = true
		mini_game.submit_input(input)
		_dispatching_active = false


func pause() -> void:
	_accepting = false
	timer.pause()
	mini_game.set_suspended(true)
	_previous_process_mode = mini_game.process_mode
	mini_game.process_mode = Node.PROCESS_MODE_DISABLED


func resume() -> void:
	mini_game.process_mode = _previous_process_mode
	mini_game.set_suspended(false)
	timer.resume()
	_accepting = true
	poll()


func dispose() -> void:
	_accepting = false
	timer.stop()
	if is_instance_valid(mini_game):
		mini_game.cancel()
		mini_game.cleanup()
		mini_game.hide()
		mini_game.queue_free()
	mini_game = null


func _on_completed(_result: Dictionary, id: int) -> void:
	_resolve(id, true, &"")


func _on_failed(reason: StringName, id: int) -> void:
	_resolve(id, false, reason)


func _resolve(id: int, success: bool, reason: StringName) -> void:
	if not _accepting or id != _id:
		return
	if not _dispatching_active and timer.expired():
		_resolve_deadline()
		return
	_settle(success, reason)


func _resolve_deadline() -> void:
	var untouched_success: bool = mini_game.deadline_policy() == BaseMiniGame.DeadlineOutcomePolicy.SUCCESS_IF_UNTOUCHED
	_settle(untouched_success, &"" if untouched_success else &"ROUND_TIMEOUT")


func _settle(success: bool, reason: StringName) -> void:
	_accepting = false
	mini_game.cancel()
	timer.stop()
	resolved.emit(_id, success, reason)

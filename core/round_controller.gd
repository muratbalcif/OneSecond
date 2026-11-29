class_name RoundController
extends RefCounted

signal resolved(round_id: int, success: bool, reason: StringName)

var timer: RoundTimer
var mini_game: BaseMiniGame
var _id: int = 0
var _accepting: bool = false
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
	return mini_game.prepare()


func start() -> void:
	mini_game.start()
	timer.start(mini_game.context.definition.time_limit_ms)
	_accepting = true


func poll() -> void:
	if _accepting and timer.expired():
		_resolve(_id, false, &"ROUND_TIMEOUT")


func submit_input(input: InputEvent) -> void:
	poll()
	if _accepting and input.device != InputEvent.DEVICE_ID_EMULATION:
		mini_game.submit_input(input)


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
	_accepting = false
	if timer.expired():
		success = false
		reason = &"ROUND_TIMEOUT"
	mini_game.cancel()
	timer.stop()
	resolved.emit(id, success, reason)

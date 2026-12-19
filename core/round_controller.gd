class_name RoundController
extends RefCounted

signal resolved(round_id: int, success: bool, reason: StringName)

var untimed: bool = false
var timer: RoundTimer
var mini_game: BaseMiniGame
var input_count: int
var reaction_usec: int = -1
var reaction_window_usec: int
var settled_elapsed_usec: int
var settled_by_input: bool
var fingerprint: int
var _handling_input: bool
var _event_elapsed_usec: int
var _latest_press_reaction_usec: int = -1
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
	if not mini_game.prepare() or not ChallengeSolvabilityValidator.validate(mini_game):
		return false
	fingerprint = mini_game.fingerprint()
	mini_game.begin_preview()
	return true


func start() -> void:
	mini_game.start()
	if untimed:
		timer.start_untimed()
	else:
		timer.start(mini_game.context.duration_ms)
	input_count = 0
	reaction_usec = -1
	_latest_press_reaction_usec = -1
	var cue: int = mini_game.reaction_cue_usec()
	reaction_window_usec = maxi(0, timer.duration_usec() - cue) if cue >= 0 else 0
	_accepting = true


func poll() -> void:
	if not _accepting:
		return
	# A scheduled outcome strictly before the deadline still applies after a slow frame.
	var elapsed: int = timer.elapsed_usec()
	var duration: int = timer.duration_usec()
	_event_elapsed_usec = elapsed if untimed else mini(elapsed, maxi(0, duration - 1))
	_dispatching_active = true
	mini_game.advance_active(_event_elapsed_usec)
	_dispatching_active = false
	if _accepting and not untimed and elapsed >= duration:
		_resolve_deadline()


func submit_input(input: InputEvent) -> void:
	poll()
	if not _accepting or input.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if timer.expired():
		poll()
		return
	_observe_input(input)
	_dispatching_active = true
	_handling_input = true
	mini_game.submit_input(input)
	_handling_input = false
	_dispatching_active = false


func _observe_input(input: InputEvent) -> void:
	if not (input is InputEventScreenTouch or input is InputEventMouseButton or input is InputEventKey):
		return
	if not input.pressed or input.is_echo():
		return
	if input is InputEventMouseButton and input.button_index != MOUSE_BUTTON_LEFT:
		return
	if (input is InputEventScreenTouch or input is InputEventMouseButton) and input.canceled:
		return
	input_count += 1
	var cue: int = mini_game.reaction_cue_usec()
	if cue >= 0 and _event_elapsed_usec >= cue:
		_latest_press_reaction_usec = _event_elapsed_usec - cue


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
	settled_by_input = _handling_input
	settled_elapsed_usec = _event_elapsed_usec if _dispatching_active else timer.elapsed_usec()
	if success:
		reaction_usec = mini_game.observed_reaction_usec
		if reaction_usec < 0:
			reaction_usec = _latest_press_reaction_usec
	mini_game.cancel()
	timer.stop()
	resolved.emit(_id, success, reason)

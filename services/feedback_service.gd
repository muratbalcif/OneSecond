extends Node

signal presented(event: FeedbackEvent)
signal cancelled(token: int)
signal progression_presented(kind: StringName, amount: int)

const CONFIG: FeedbackConfig = preload("res://data/feedback_config.tres")

var coordinator: FeedbackCoordinator = FeedbackCoordinator.new(CONFIG)
var _serial: int = 0
var _last_result: int = 0
var _dispatch_scheduled: bool = false


func _ready() -> void:
	AppState.foreground_changed.connect(_foreground)


func reserve_token() -> int:
	_serial += 1
	return _serial


func begin_round() -> int:
	var previous: int = coordinator.active_token
	if previous != FeedbackCoordinator.GLOBAL:
		end_round(previous)
	var token: int = reserve_token()
	coordinator.begin(token)
	return token


func end_round(token: int) -> void:
	if token != coordinator.active_token or token == FeedbackCoordinator.GLOBAL:
		return
	coordinator.cancel_round(token)
	AudioService.cancel_round(token)
	HapticService.cancel()
	cancelled.emit(token)


func pause_round(token: int) -> void:
	if token != coordinator.active_token or token == FeedbackCoordinator.GLOBAL:
		return
	coordinator.suspend(token)
	AudioService.cancel_round(token)
	HapticService.cancel()
	cancelled.emit(token)


func resume_round(token: int) -> void:
	coordinator.resume(token)


func play(kind: FeedbackEvent.Kind, token: int = FeedbackCoordinator.GLOBAL,
		point: Vector2 = Vector2.INF, strength: int = 0) -> bool:
	if not AppState.foreground:
		return false
	return _present(coordinator.offer(kind, token, point, strength))


func pressure(token: int, duration_ms: int, remaining_ms: int) -> void:
	if AppState.foreground and SaveService.store.time_warnings:
		_present(coordinator.pressure(token, duration_ms, remaining_ms))


func ui_click() -> void:
	play(FeedbackEvent.Kind.UI_CLICK)


func results(run_token: int, new_record: bool, reason: StringName = &"") -> bool:
	if run_token <= _last_result:
		return false
	_last_result = run_token
	if new_record:
		return play(FeedbackEvent.Kind.NEW_RECORD)
	match reason:
		&"SESSION_COMPLETE": return play(FeedbackEvent.Kind.SESSION_COMPLETE)
		&"PRACTICE_COMPLETE": return play(FeedbackEvent.Kind.PRACTICE_COMPLETE)
	return play(FeedbackEvent.Kind.GAME_OVER)


func _present(event: FeedbackEvent) -> bool:
	if event == null:
		return false
	if not _dispatch_scheduled and coordinator.pending_count() > 0:
		_dispatch_scheduled = true
		_dispatch.call_deferred()
	presented.emit(event)
	return true


func _dispatch() -> void:
	_dispatch_scheduled = false
	var event: FeedbackEvent = coordinator.take_pending()
	if event == null or not AppState.foreground:
		return
	var priority: int = CONFIG.priority(event.kind)
	var audio_cue: StringName = CONFIG.audio_for(event)
	var haptic_cue: StringName = CONFIG.haptic_for(event)
	if not audio_cue.is_empty():
		AudioService.play_cue(audio_cue, priority, event.token)
	if not haptic_cue.is_empty():
		HapticService.play_semantic(haptic_cue, priority)


func _foreground(active: bool) -> void:
	if not active:
		coordinator.cancel_all()
		AudioService.clear_round()
		HapticService.cancel()
		cancelled.emit(coordinator.active_token)


func progression(kind: StringName, amount: int) -> void:
	if not AppState.foreground:
		return
	progression_presented.emit(kind, amount)
	if coordinator.active_token != FeedbackCoordinator.GLOBAL:
		return
	match kind:
		&"ACHIEVEMENT_UNLOCKED", &"PLAYER_LEVEL_UP", &"WEEKLY_CHALLENGE_COMPLETE", &"STREAK_MILESTONE":
			play(FeedbackEvent.Kind.NEW_RECORD)
		&"REWARD_CLAIMED":
			play(FeedbackEvent.Kind.UI_CLICK)

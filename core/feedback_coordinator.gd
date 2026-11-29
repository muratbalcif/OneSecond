class_name FeedbackCoordinator
extends RefCounted

const GLOBAL: int = -1

var active_token: int = GLOBAL
var paused: bool = false
var _config: FeedbackConfig
var _seen: Dictionary = {}
var _settled: bool = false
var _warnings: int = 0
var _pending: FeedbackEvent


func _init(config: FeedbackConfig) -> void:
	_config = config


func begin(token: int) -> void:
	cancel_round(active_token)
	active_token = token
	paused = false
	_seen.clear()
	_settled = false
	_warnings = 0


func suspend(token: int) -> void:
	if token != active_token or token == GLOBAL:
		return
	paused = true
	_cancel_pending(token)


func resume(token: int) -> void:
	if token == active_token:
		paused = false


func cancel_round(token: int) -> void:
	if token != active_token or token == GLOBAL:
		return
	_cancel_pending(token)
	active_token = GLOBAL


func cancel_all() -> void:
	_pending = null
	paused = active_token != GLOBAL


func offer(kind: FeedbackEvent.Kind, token: int, point: Vector2 = Vector2.INF, strength: int = 0) -> FeedbackEvent:
	if _is_global(kind):
		if token != GLOBAL:
			return null
	elif token == GLOBAL or token != active_token or paused or not _accept_round_event(kind):
		return null
	var event := FeedbackEvent.new(kind, token, point, strength)
	if _config.audio_for(event) != &"" or _config.haptic_for(event) != &"":
		if _pending == null or _config.priority(event.kind) > _config.priority(_pending.kind):
			_pending = event
	return event


func pressure(token: int, duration: int, remaining: int) -> FeedbackEvent:
	if token == GLOBAL or token != active_token or paused or _settled or remaining <= 0:
		return null
	var critical: bool = remaining * 5 < duration
	var mask: int = 2 if critical else 1
	if not critical and (duration <= 1000 or remaining * 2 > duration):
		return null
	if _warnings & mask or (not critical and _warnings & 2):
		return null
	_warnings |= mask
	return offer(FeedbackEvent.Kind.TIME_WARNING, token)


func take_pending() -> FeedbackEvent:
	var result: FeedbackEvent = _pending
	_pending = null
	return result


func pending_count() -> int:
	return int(_pending != null)


func _accept_round_event(kind: FeedbackEvent.Kind) -> bool:
	match kind:
		FeedbackEvent.Kind.ROUND_SUCCESS, FeedbackEvent.Kind.ROUND_FAILURE, FeedbackEvent.Kind.ROUND_TIMEOUT, \
		FeedbackEvent.Kind.LIFE_LOST, FeedbackEvent.Kind.LAST_LIFE, FeedbackEvent.Kind.PRACTICE_MISS:
			if _settled:
				return false
			_settled = true
		FeedbackEvent.Kind.ROUND_READY, FeedbackEvent.Kind.ROUND_START, FeedbackEvent.Kind.LEVEL_UP:
			if _settled or _seen.has(kind):
				return false
			_seen[kind] = true
		FeedbackEvent.Kind.COMBO_MILESTONE:
			if _seen.has(kind):
				return false
			_seen[kind] = true
		_:
			if _settled:
				return false
	return true


func _is_global(kind: FeedbackEvent.Kind) -> bool:
	return kind in [FeedbackEvent.Kind.UI_CLICK, FeedbackEvent.Kind.NEW_RECORD, FeedbackEvent.Kind.GAME_OVER, FeedbackEvent.Kind.SESSION_COMPLETE, FeedbackEvent.Kind.PRACTICE_COMPLETE]


func _cancel_pending(token: int) -> void:
	if _pending != null and _pending.token == token:
		_pending = null

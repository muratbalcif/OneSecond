class_name RoundTimer
extends RefCounted

const DEFAULT_DURATION_MS: int = 1000

var _deadline_usec: int = -1
var _paused_usec: int = -1
var _clock: Callable


func _init(clock: Callable = Time.get_ticks_usec) -> void:
	_clock = clock


func start(duration_ms: int = DEFAULT_DURATION_MS) -> void:
	_deadline_usec = _now() + duration_ms * 1000
	_paused_usec = -1


func expired() -> bool:
	return _deadline_usec >= 0 and _now() >= _deadline_usec


func remaining_ms() -> int:
	var remaining: int = _paused_usec if _deadline_usec < 0 else _deadline_usec - _now()
	return ceili(maxi(remaining, 0) / 1000.0)


func pause() -> void:
	if _deadline_usec >= 0:
		_paused_usec = maxi(_deadline_usec - _now(), 0)
		_deadline_usec = -1


func resume() -> void:
	if _paused_usec >= 0:
		_deadline_usec = _now() + _paused_usec
		_paused_usec = -1


func stop() -> void:
	_deadline_usec = -1
	_paused_usec = -1


func _now() -> int:
	return int(_clock.call())

class_name RoundTimer
extends RefCounted

const DEFAULT_DURATION_MS: int = 1000

var _untimed: bool = false
var _active_since: int = -1
var _accumulated: int = 0
var _duration_usec: int = 0
var _deadline_usec: int = -1
var _paused_usec: int = -1
var _clock: Callable


func _init(clock: Callable = Time.get_ticks_usec) -> void:
	_clock = clock


func start(duration_ms: int = DEFAULT_DURATION_MS) -> void:
	_untimed = false
	_duration_usec = duration_ms * 1000
	_deadline_usec = _now() + _duration_usec
	_paused_usec = -1


func start_untimed() -> void:
	stop()
	_untimed = true
	_accumulated = 0
	_active_since = _now()


func expired() -> bool:
	return _deadline_usec >= 0 and _now() >= _deadline_usec


func duration_usec() -> int:
	return _duration_usec


func remaining_ms() -> int:
	return ceili(_remaining_usec() / 1000.0)


## An elapsed-time view of the same deadline. Paused time is excluded.
func elapsed_usec() -> int:
	if _untimed:
		return _accumulated + (_now() - _active_since if _active_since >= 0 else 0)
	return _duration_usec - _remaining_usec() if _deadline_usec >= 0 or _paused_usec >= 0 else 0


func _remaining_usec() -> int:
	var remaining: int = _paused_usec if _deadline_usec < 0 else _deadline_usec - _now()
	return maxi(remaining, 0)


func pause() -> void:
	if _untimed and _active_since >= 0:
		_accumulated += _now() - _active_since
		_active_since = -1
	if _deadline_usec >= 0:
		_paused_usec = maxi(_deadline_usec - _now(), 0)
		_deadline_usec = -1


func resume() -> void:
	if _untimed and _active_since < 0:
		_active_since = _now()
	if _paused_usec >= 0:
		_deadline_usec = _now() + _paused_usec
		_paused_usec = -1


func stop() -> void:
	_untimed = false
	_active_since = -1
	_deadline_usec = -1
	_paused_usec = -1


func _now() -> int:
	return int(_clock.call())

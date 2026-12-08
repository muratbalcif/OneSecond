class_name CountdownFeedback
extends RefCounted

var _round_id: int = -1
var _warned: bool


func should_warn(round_id: int, total_ms: int, remaining_ms: int, phase: GameState.Phase, enabled: bool) -> bool:
	if round_id != _round_id:
		_round_id = round_id
		_warned = false
	if _warned or not enabled or phase != GameState.Phase.PLAYING or remaining_ms <= 0 or remaining_ms * 5 >= total_ms:
		return false
	_warned = true
	return true



func update(round_id: int, total_ms: int, remaining_ms: int, phase: GameState.Phase) -> void:
	if should_warn(round_id, total_ms, remaining_ms, phase,
			SaveService.store.time_warnings and SaveService.store.haptics and not SettingsService.reduced_motion):
		HapticService.pulse(18)

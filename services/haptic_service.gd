extends Node

const CONFIG: FeedbackHapticConfig = preload("res://data/haptic_config.tres")

var clock: Callable = Time.get_ticks_usec
var platform_supported: Callable = _platform_supported
var vibration_output: Callable = Input.vibrate_handheld
var _last_usec: int = -1000000
var _active_until_usec: int
var _last_priority: int


func _ready() -> void:
	SettingsService.changed.connect(_on_settings_changed)
	AppState.foreground_changed.connect(_on_foreground_changed)


func play_semantic(cue: StringName, priority: int = 0) -> bool:
	if not CONFIG.durations_ms.has(cue):
		return false
	return _dispatch(CONFIG.durations_ms[cue], priority)


func pulse(duration_ms: int = 35) -> void:
	_dispatch(clampi(duration_ms, 1, 50), 0)


func _dispatch(duration_ms: int, priority: int) -> bool:
	if not SaveService.store.haptics or not AppState.foreground or not bool(platform_supported.call()):
		return false
	var now: int = int(clock.call())
	var elapsed_since_pulse: int = now - _last_usec
	if elapsed_since_pulse < CONFIG.absolute_gap_ms * 1000:
		return false
	if elapsed_since_pulse < CONFIG.minimum_gap_ms * 1000 and priority <= _last_priority:
		return false
	_last_usec = now
	_last_priority = priority
	_active_until_usec = now + duration_ms * 1000
	vibration_output.call(duration_ms)
	return true


func cancel() -> void:
	if _active_until_usec > int(clock.call()) and bool(platform_supported.call()):
		vibration_output.call(0)
	_active_until_usec = 0


func _platform_supported() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")


func _on_settings_changed() -> void:
	if not SaveService.store.haptics:
		cancel()


func _on_foreground_changed(active: bool) -> void:
	if not active:
		cancel()

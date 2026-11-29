class_name GameSession
extends RefCounted

signal phase_changed(phase: GameState.Phase)

var phase: GameState.Phase = GameState.Phase.IDLE
var suspended: GameState.Phase = GameState.Phase.IDLE
var round_id: int = 0
var seed_value: int
var _configuration: RunConfigurationSnapshot
var configuration: RunConfigurationSnapshot:
	get: return _configuration
	set(_value): pass


func _init(run_seed: int, config: RunConfiguration = null) -> void:
	var settings: RunConfiguration = config if config != null else RunConfiguration.new()
	seed_value = settings.seed_override if settings.seed_override >= 0 else run_seed
	_configuration = settings.snapshot(seed_value)


func advance(next: GameState.Phase) -> bool:
	if not GameState.allows(phase, next, suspended):
		return false
	if next == GameState.Phase.PAUSED:
		suspended = phase
	if next == GameState.Phase.PREPARING:
		round_id += 1
	phase = next
	phase_changed.emit(phase)
	return true

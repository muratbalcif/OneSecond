class_name GameSession
extends RefCounted

signal phase_changed(phase: GameState.Phase)

var phase: GameState.Phase = GameState.Phase.IDLE
var suspended: GameState.Phase = GameState.Phase.IDLE
var round_id: int = 0
var seed_value: int


func _init(run_seed: int) -> void:
	seed_value = run_seed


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

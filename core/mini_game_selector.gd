class_name MiniGameSelector
extends RefCounted

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(run_seed: int) -> void:
	_rng.seed = run_seed


func pick(registry: MiniGameRegistry, level: int) -> MiniGameDefinition:
	var matches: Array[MiniGameDefinition] = registry.eligible(level)
	if matches.is_empty():
		return null
	return matches[_rng.randi_range(0, matches.size() - 1)]


func next_seed() -> int:
	return _rng.randi()

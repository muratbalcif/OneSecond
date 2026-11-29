class_name MiniGameSelector
extends RefCounted

var _previous: StringName
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(run_seed: int) -> void:
	_rng.seed = run_seed


func pick(registry: MiniGameRegistry, level: int, allow_multitouch: bool = false) -> MiniGameDefinition:
	var matches: Array[MiniGameDefinition] = registry.eligible(level, allow_multitouch)
	if matches.is_empty():
		return null
	if matches.size() > 1:
		for index: int in range(matches.size()):
			if matches[index].id == _previous:
				matches.remove_at(index)
				break
	var chosen: MiniGameDefinition = matches[_rng.randi_range(0, matches.size() - 1)]
	_previous = chosen.id
	return chosen


func next_seed() -> int:
	return _rng.randi()

class_name MiniGameRegistry
extends Resource

@export var definitions: Array[MiniGameDefinition] = []


func is_valid() -> bool:
	if definitions.is_empty():
		return false
	var ids: Dictionary = {}
	for definition: MiniGameDefinition in definitions:
		if definition == null or not definition.is_valid() or ids.has(definition.id):
			return false
		ids[definition.id] = true
	return true


func eligible(level: int, allow_multitouch: bool = false) -> Array[MiniGameDefinition]:
	var matches: Array[MiniGameDefinition] = []
	for definition: MiniGameDefinition in definitions:
		if definition.input_type == MiniGameDefinition.InputType.MULTITOUCH and not allow_multitouch:
			continue
		if level >= definition.minimum_difficulty and level <= definition.maximum_difficulty:
			matches.append(definition)
	return matches

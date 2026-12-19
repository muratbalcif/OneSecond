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


func eligible(level: int, allow_multitouch: bool = false, duration_ms: int = 1000,
		allow_color_only: bool = false, category: StringName = &"") -> Array[MiniGameDefinition]:
	var matches: Array[MiniGameDefinition] = []
	var effective_duration: int = RoundDuration.normalize(duration_ms)
	for definition: MiniGameDefinition in definitions:
		if definition == null or not definition.is_valid() or not definition.enabled:
			continue
		if not category.is_empty() and definition.category != category:
			continue
		if definition.input_type == MiniGameDefinition.InputType.MULTITOUCH and not allow_multitouch:
			continue
		if definition.requires_color_discrimination and not allow_color_only:
			continue
		if effective_duration < definition.minimum_duration_at(level) or effective_duration > definition.maximum_duration_ms:
			continue
		if level >= definition.minimum_difficulty and level <= definition.maximum_difficulty:
			matches.append(definition)
	return matches

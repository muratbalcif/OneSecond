class_name GameModeRegistry
extends Resource

const CATALOG: Array[GameModeDefinition] = [
	preload("res://data/modes/classic.tres"),
	preload("res://data/modes/survival.tres"),
	preload("res://data/modes/marathon.tres"),
	preload("res://data/modes/zen.tres"),
	preload("res://data/modes/extreme.tres"),
	preload("res://data/modes/category_master.tres"),
]

@export var definitions: Array[GameModeDefinition] = CATALOG.duplicate()


static func by_id(mode_id: StringName) -> GameModeDefinition:
	for definition: GameModeDefinition in CATALOG:
		if definition.id == mode_id:
			return definition
	return null


func is_valid() -> bool:
	var ids: Dictionary = {}
	for definition: GameModeDefinition in definitions:
		if definition == null or not definition.is_valid() or ids.has(definition.id) or by_id(definition.id) == null:
			return false
		ids[definition.id] = true
	return ids.size() == CATALOG.size()


static func categories(registry: MiniGameRegistry) -> Array[StringName]:
	var ids: Array[StringName] = []
	if registry != null:
		for game: MiniGameDefinition in registry.definitions:
			if game != null and game.is_valid() and game.category not in ids:
				ids.append(game.category)
	ids.sort()
	return ids

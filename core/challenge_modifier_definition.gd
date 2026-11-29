class_name ChallengeModifierDefinition
extends Resource

enum Kind { REVERSE_RULE, ADDITIONAL_DISTRACTOR, MIRROR_LAYOUT, MOVEMENT, MEMORY_PREVIEW, DUAL_CONDITION }

@export var kind: Kind
@export var game_ids: Array[StringName]
@export var input_type: MiniGameDefinition.InputType = MiniGameDefinition.InputType.TAP
@export_range(1, 10) var minimum_difficulty: int = 6
@export var minimum_duration_ms: int = 1000
@export var minimum_preview_ms: int = 0


func supports(definition: MiniGameDefinition, level: int, duration_ms: int) -> bool:
	return definition.id in game_ids and definition.input_type == input_type \
		and level >= minimum_difficulty and duration_ms >= minimum_duration_ms

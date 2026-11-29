class_name ChallengeModifierRegistry
extends RefCounted

const CATALOG: Array[ChallengeModifierDefinition] = [
	preload("res://data/modifiers/reverse_rule.tres"),
	preload("res://data/modifiers/additional_distractor.tres"),
	preload("res://data/modifiers/mirror_layout.tres"),
	preload("res://data/modifiers/movement.tres"),
	preload("res://data/modifiers/memory_preview.tres"),
	preload("res://data/modifiers/dual_condition.tres"),
]


static func pick(definition: MiniGameDefinition, level: int, duration_ms: int, seed_value: int) -> ChallengeModifierDefinition:
	if level < 6:
		return null
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(seed_value ^ 0x431787)
	if rng.randi_range(0, 3) != 0:
		return null
	for modifier: ChallengeModifierDefinition in CATALOG:
		if modifier.supports(definition, level, duration_ms):
			return modifier
	return null


static func is_compatible(modifier: ChallengeModifierDefinition, definition: MiniGameDefinition, level: int, duration_ms: int) -> bool:
	if modifier.kind < 0 or modifier.kind >= CATALOG.size():
		return false
	var canonical: ChallengeModifierDefinition = CATALOG[modifier.kind]
	return canonical.supports(definition, level, duration_ms) and modifier.supports(definition, level, duration_ms)

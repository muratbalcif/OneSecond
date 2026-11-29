class_name DifficultyManager
extends Resource

@export_range(1, 100) var rounds_per_level: int = 5
@export_range(1, 10) var maximum_level: int = 5


@warning_ignore("integer_division")
func level_for(score: int) -> int:
	return mini(1 + score / rounds_per_level, maximum_level)

class_name DifficultyManager
extends Resource

const DEFAULT_THRESHOLDS: Array[int] = [0, 5, 15, 30, 50, 75, 100, 150, 200, 300]

@export var score_thresholds: Array[int] = [0, 5, 15, 30, 50, 75, 100, 150, 200, 300]
@export_range(1, 10) var maximum_level: int = 10


func level_for(score: int) -> int:
	var thresholds: Array[int] = score_thresholds if _valid_thresholds() else DEFAULT_THRESHOLDS
	for index: int in range(clampi(maximum_level, 1, thresholds.size()) - 1, 0, -1):
		if score >= thresholds[index]:
			return index + 1
	return 1


func _valid_thresholds() -> bool:
	if score_thresholds.size() != DEFAULT_THRESHOLDS.size() or score_thresholds[0] != 0:
		return false
	for index: int in range(1, score_thresholds.size()):
		if score_thresholds[index] <= score_thresholds[index - 1]:
			return false
	return true

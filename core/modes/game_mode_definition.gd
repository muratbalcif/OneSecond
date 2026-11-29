class_name GameModeDefinition
extends Resource

enum Failure { END_RUN, DEDUCT_LIFE, CONTINUE, PRACTICE }

@export var id: StringName
@export var name_key: StringName
@export var description_key: StringName
@export var supported_durations: Array[int] = [1000, 2000, 3000, 4000, 5000]
@export var default_duration_ms: int = 1000
@export var session_duration_ms: int
@export var initial_lives: int
@export var failure: Failure = Failure.END_RUN
@export var minimum_level: int = 1
@export var record_eligible: bool = true
@export var untimed: bool = false
@export var category_required: bool = false
@export var allows_personalization: bool = false
@export var allows_multitouch: bool = true
@export var points_per_success: int = 1


func is_valid() -> bool:
	if id.is_empty() or name_key.is_empty() or description_key.is_empty() or points_per_success != 1:
		return false
	if minimum_level < 1 or minimum_level > 10 or session_duration_ms < 0 or initial_lives < 0:
		return false
	if untimed:
		return supported_durations.is_empty() and not record_eligible and failure == Failure.PRACTICE
	if supported_durations.is_empty() or default_duration_ms not in supported_durations:
		return false
	for duration: int in supported_durations:
		if duration not in RoundDuration.VALUES or supported_durations.count(duration) != 1:
			return false
	return failure != Failure.DEDUCT_LIFE or initial_lives > 0

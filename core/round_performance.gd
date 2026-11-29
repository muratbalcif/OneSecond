class_name RoundPerformance
extends RefCounted

var id: StringName
var category: StringName
var duration_ms: int = 1000
var difficulty: int = 1
var success: bool = false
var reason: StringName
var active_usec: int = 0
var input_count: int = 0
var reaction_usec: int = -1
var reaction_window_usec: int = 0


func normalized_reaction() -> float:
	if not success or reaction_usec < 0:
		return -1.0
	var selected_usec: int = RoundDuration.normalize(duration_ms) * 1000
	var window_usec: int = mini(reaction_window_usec, selected_usec) if reaction_window_usec > 0 else selected_usec
	return clampf(float(reaction_usec) / float(window_usec), 0.0, 1.0)

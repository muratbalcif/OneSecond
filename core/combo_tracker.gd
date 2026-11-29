class_name ComboTracker
extends RefCounted

const MILESTONES: Dictionary[int, StringName] = {
	5: &"COMBO_NICE", 10: &"COMBO_GREAT", 25: &"COMBO_AMAZING",
	50: &"COMBO_UNSTOPPABLE", 100: &"COMBO_LEGENDARY",
}

var streak: int = 0
var key: StringName


func award() -> void:
	streak += 1
	key = MILESTONES.get(streak, &"")


func reset() -> void:
	streak = 0
	key = &""

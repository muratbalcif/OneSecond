class_name PlayerSkillProfile
extends RefCounted

var duration_ms: int = 1000
var sample_count: int = 0
var success_rate: float = 0.0
var average_normalized_reaction: float = -1.0
var _category_samples: Dictionary[StringName, int] = {}
var _category_successes: Dictionary[StringName, int] = {}


func category_count(category: StringName) -> int:
	return _category_samples.get(category, 0)


func category_rate(category: StringName) -> float:
	var count: int = category_count(category)
	return float(_category_successes.get(category, 0)) / float(count) if count > 0 else success_rate


func record(sample: RoundPerformance) -> void:
	_category_samples[sample.category] = category_count(sample.category) + 1
	if sample.success:
		_category_successes[sample.category] = _category_successes.get(sample.category, 0) + 1

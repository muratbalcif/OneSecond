class_name PerformanceAnalyzer
extends RefCounted

const MIN_REACTION_SAMPLES: int = 3

var _windows: Dictionary[int, PerformanceWindow] = {}
var _run: RunPerformance = RunPerformance.new()


func record(sample: RoundPerformance) -> void:
	_window(RoundDuration.normalize(sample.duration_ms)).append(sample)
	_run.round_count += 1
	_run.highest_difficulty = maxi(_run.highest_difficulty, sample.difficulty)
	if sample.success:
		_run.successful_rounds += 1
		_run.successful_streak += 1
		_run.longest_streak = maxi(_run.longest_streak, _run.successful_streak)
		if sample.normalized_reaction() >= 0.0:
			_run.reaction_count += 1
			_run.reaction_total_usec += sample.reaction_usec
			if _run.best_reaction_usec < 0 or sample.reaction_usec < _run.best_reaction_usec:
				_run.best_reaction_usec = sample.reaction_usec
			if _run.reaction_count >= MIN_REACTION_SAMPLES:
				_run.average_reaction_ms = roundi(float(_run.reaction_total_usec) / _run.reaction_count / 1000.0)
	else:
		_run.successful_streak = 0
		if sample.reason == &"ROUND_TIMEOUT":
			_run.timeout_count += 1
		elif sample.input_count > 0:
			_run.incorrect_input_count += 1


func summary() -> RunPerformance:
	return _run


func profile(duration_ms: int) -> PlayerSkillProfile:
	var result := PlayerSkillProfile.new()
	result.duration_ms = RoundDuration.normalize(duration_ms)
	if not _windows.has(result.duration_ms):
		return result
	var successes: int = 0
	var reactions: int = 0
	var normalized_total: float = 0.0
	var window: PerformanceWindow = _windows[result.duration_ms]
	result.sample_count = window.samples.size()
	for sample: RoundPerformance in window.samples:
		result.record(sample)
		successes += int(sample.success)
		var normalized: float = sample.normalized_reaction()
		if normalized >= 0.0:
			normalized_total += normalized
			reactions += 1
	if result.sample_count > 0:
		result.success_rate = float(successes) / result.sample_count
	if reactions > 0:
		result.average_normalized_reaction = normalized_total / reactions
	return result


func export_profiles() -> Dictionary:
	var data: Dictionary = {}
	for duration: int in _windows:
		var recorded: Array[Dictionary] = []
		for sample: RoundPerformance in _windows[duration].samples:
			recorded.append({
				"id": String(sample.id), "category": String(sample.category), "difficulty": sample.difficulty,
				"success": sample.success, "reason": String(sample.reason), "active_usec": sample.active_usec,
				"input_count": sample.input_count, "reaction_usec": sample.reaction_usec,
				"reaction_window_usec": sample.reaction_window_usec,
			})
		data[str(duration)] = recorded
	return data


func restore_profiles(data: Variant, untimed: bool = false) -> void:
	if not data is Dictionary:
		return
	_windows.clear()
	for duration: int in RoundDuration.VALUES:
		var recorded: Variant = data.get(str(duration), [])
		if not recorded is Array:
			continue
		for index: int in range(maxi(0, recorded.size() - PerformanceWindow.CAPACITY), recorded.size()):
			var item: Variant = recorded[index]
			if not item is Dictionary:
				continue
			var sample := RoundPerformance.new()
			sample.duration_ms = duration
			sample.id = _name(item.get("id"))
			sample.category = _name(item.get("category"))
			if sample.id.is_empty() or sample.category.is_empty() or not item.get("success") is bool:
				continue
			sample.success = item["success"]
			sample.reason = _name(item.get("reason"))
			sample.difficulty = _integer(item.get("difficulty"), 1, 10)
			sample.active_usec = _integer(item.get("active_usec"), 0, 86400000000 if untimed else duration * 1000)
			sample.input_count = _integer(item.get("input_count"), 0, 1000000)
			sample.reaction_usec = _integer(item.get("reaction_usec"), -1, sample.active_usec)
			sample.reaction_window_usec = _integer(item.get("reaction_window_usec"), 0, duration * 1000)
			_window(duration).append(sample)


func _window(duration_ms: int) -> PerformanceWindow:
	if not _windows.has(duration_ms):
		_windows[duration_ms] = PerformanceWindow.new()
	return _windows[duration_ms]


static func _name(value: Variant) -> StringName:
	return StringName(value) if value is String and value.length() <= 96 else &""


static func _integer(value: Variant, minimum: int, maximum: int) -> int:
	if (value is int or value is float) and is_finite(float(value)) \
			and value >= minimum and value <= maximum and floorf(float(value)) == float(value):
		return int(value)
	return minimum

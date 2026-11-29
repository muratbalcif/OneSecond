class_name LocalStatistics
extends RefCounted

const LIMIT: int = 9000000000000000
const FIELDS: Array[String] = [
	"runs", "successes", "level", "streak", "reaction_count", "reaction_total_usec",
]

var _durations: Dictionary = {}


func record(duration_ms: int, run: RunPerformance) -> void:
	var key: String = str(RoundDuration.normalize(duration_ms))
	var row: Dictionary = snapshot(duration_ms)
	row["runs"] = mini(LIMIT, int(row["runs"]) + 1)
	row["successes"] = mini(LIMIT, int(row["successes"]) + run.successful_rounds)
	row["level"] = maxi(row["level"], run.highest_difficulty)
	row["streak"] = maxi(row["streak"], run.longest_streak)
	if run.reaction_count > 0:
		row["reaction_count"] = mini(LIMIT, int(row["reaction_count"]) + run.reaction_count)
		row["reaction_total_usec"] = mini(LIMIT, int(row["reaction_total_usec"]) + run.reaction_total_usec)
		if row["best_reaction_usec"] < 0 or run.best_reaction_usec < row["best_reaction_usec"]:
			row["best_reaction_usec"] = run.best_reaction_usec
	_durations[key] = row


func snapshot(duration_ms: int) -> Dictionary:
	var key: String = str(RoundDuration.normalize(duration_ms))
	return _durations.get(key, _decode({})).duplicate()


func restore(payload: Variant) -> void:
	_durations.clear()
	if not payload is Dictionary:
		return
	for duration_ms: int in RoundDuration.VALUES:
		var key: String = str(duration_ms)
		var row: Variant = payload.get(key)
		if row is Dictionary:
			_durations[key] = _decode(row)


func export_data() -> Dictionary:
	return _durations.duplicate(true)


func _decode(row: Dictionary) -> Dictionary:
	var normalized: Dictionary = {}
	for field: String in FIELDS:
		normalized[field] = _number(row.get(field), 0, 10 if field == "level" else LIMIT)
	normalized["best_reaction_usec"] = _number(row.get("best_reaction_usec"), -1, 5000000)
	return normalized


func _number(value: Variant, floor_value: int, ceiling: int) -> int:
	if (value is int or value is float) and is_finite(float(value)) \
			and value >= floor_value and value <= ceiling and floorf(float(value)) == float(value):
		return int(value)
	return floor_value

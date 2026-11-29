class_name ModeStatistics
extends RefCounted

const LIMIT: int = 9000000000000000
const TOTALS: Array[String] = [
	"runs", "successes", "failures", "lives_consumed", "session_active_ms",
	"reaction_count", "reaction_total_usec",
]

var _rows: Dictionary[String, Dictionary] = {}


func record(partition: String, run: RunPerformance) -> void:
	if partition.is_empty():
		return
	var row: Dictionary = snapshot(partition)
	_sum(row, "runs", 1)
	_sum(row, "successes", run.successful_rounds)
	_sum(row, "failures", run.failed_rounds)
	_sum(row, "lives_consumed", run.lives_consumed)
	_sum(row, "session_active_ms", run.session_active_ms)
	_sum(row, "reaction_count", run.reaction_count)
	_sum(row, "reaction_total_usec", run.reaction_total_usec)
	row["level"] = maxi(row["level"], clampi(run.highest_difficulty, 0, 10))
	row["streak"] = maxi(row["streak"], run.longest_streak)
	if run.best_reaction_usec >= 0 and (row["best_reaction_usec"] < 0 or run.best_reaction_usec < row["best_reaction_usec"]):
		row["best_reaction_usec"] = run.best_reaction_usec
	row["end_reason"] = _reason(String(run.end_reason))
	var categories: Dictionary = row["practiced_categories"]
	for category: StringName in run.practiced_categories:
		if RecordKey.has_category(category):
			_sum(categories, String(category), 1)
	_rows[partition] = row


func snapshot(partition: String) -> Dictionary:
	if _rows.has(partition):
		return _rows[partition].duplicate(true)
	return _decode({})


func restore(payload: Variant) -> void:
	_rows.clear()
	if not payload is Dictionary:
		return
	for raw_key: Variant in payload:
		var key: String = RecordKey.validate_storage_key(raw_key, true)
		var row: Variant = payload[raw_key]
		if not key.is_empty() and row is Dictionary:
			_rows[key] = _decode(row)


func migrate_classic(legacy: LocalStatistics) -> void:
	for duration: int in RoundDuration.VALUES:
		var row: Dictionary = legacy.snapshot(duration)
		if row["runs"] > 0:
			_rows[RecordKey.partition_id(&"classic", duration, &"", false)] = _decode(row)


func export_data() -> Dictionary:
	return _rows.duplicate(true)


func _decode(row: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for field: String in TOTALS:
		result[field] = _number(row.get(field), 0, LIMIT)
	result["level"] = _number(row.get("level"), 0, 10)
	result["streak"] = _number(row.get("streak"), 0, LIMIT)
	result["best_reaction_usec"] = _number(row.get("best_reaction_usec"), -1, LIMIT)
	result["end_reason"] = _reason(row.get("end_reason"))
	var categories: Dictionary = {}
	var encoded: Variant = row.get("practiced_categories")
	if encoded is Dictionary:
		for category: Variant in encoded:
			if category is String and RecordKey.has_category(StringName(category)):
				categories[category] = _number(encoded[category], 0, LIMIT)
	result["practiced_categories"] = categories
	return result


func _reason(value: Variant) -> String:
	return value if value is String and value.length() <= 96 else ""


func _sum(row: Dictionary, key: String, amount: int) -> void:
	row[key] = mini(LIMIT, int(row.get(key, 0)) + clampi(amount, 0, LIMIT))


func _number(value: Variant, lower: int, upper: int) -> int:
	if (value is int or value is float) and is_finite(float(value)) \
			and value >= lower and value <= upper and floorf(float(value)) == float(value):
		return int(value)
	return lower

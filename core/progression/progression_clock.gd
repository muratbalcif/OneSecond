class_name ProgressionClock
extends RefCounted

const SECONDS_PER_DAY: int = 86400

var _utc_source: Callable


func _init(utc_source: Callable = Callable()) -> void:
	_utc_source = utc_source


func now() -> int:
	if _utc_source.is_valid():
		return int(_utc_source.call())
	return floori(Time.get_unix_time_from_system())


static func day_index(timestamp: int) -> int:
	return floori(float(timestamp) / SECONDS_PER_DAY)


static func day(timestamp: int) -> String:
	return Time.get_date_string_from_unix_time(timestamp)


static func next_day(timestamp: int) -> int:
	return (day_index(timestamp) + 1) * SECONDS_PER_DAY


static func week(timestamp: int) -> String:
	var index: int = day_index(timestamp)
	# Unix epoch was a Thursday, three days after the start of its ISO week.
	var weekday: int = posmod(index + 3, 7)
	var thursday: int = (index + 3 - weekday) * SECONDS_PER_DAY
	var year: int = Time.get_datetime_dict_from_unix_time(thursday).year
	var january_four: int = day_index(Time.get_unix_time_from_datetime_dict({
		"year": year, "month": 1, "day": 4,
	}))
	var first_monday: int = january_four - posmod(january_four + 3, 7)
	var number: int = floori(float(index - first_monday) / 7.0) + 1
	return "%04d-W%02d" % [year, number]


static func next_week(timestamp: int) -> int:
	var index: int = day_index(timestamp)
	return (index + 7 - posmod(index + 3, 7)) * SECONDS_PER_DAY

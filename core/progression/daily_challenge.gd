class_name DailyChallenge
extends RefCounted

const ROUND_COUNT: int = 10
## Existing daily scoring, stated for the UI: one point per correct round, and a miss never ends the run
## (GameController keeps `_continue_after_failure` on for daily runs).
const POINTS_PER_CORRECT: int = 1
const CONTINUES_AFTER_MISS: bool = true
const GENERATOR_VERSION: int = 1
const RULESET_VERSION: int = 1
const DIFFICULTY: int = 5
# This ruleset has a fixed catalog of microgames with a unique target, direction,
# answer, or sequence. New games enter daily rotation under a new ruleset.
const RULESET_GAMES: Array[StringName] = [
	&"arrow_hunt", &"color_choice", &"color_conflict", &"color_memory", &"count_objects",
	&"find_pair", &"largest_shape", &"mirror_match", &"missing_number", &"missing_piece",
	&"multi_touch", &"number_memory", &"odd_shape", &"quick_math", &"reverse_swipe",
	&"sequence_tap", &"smallest_shape", &"swipe_direction", &"tap_target",
]


class RoundSpec:
	var definition: MiniGameDefinition
	var seed: int

	func _init(game: MiniGameDefinition, round_seed: int) -> void:
		definition = game
		seed = round_seed


var _date: String
var _duration_ms: int
var _allow_multitouch: bool
var _allow_color_only: bool

var date: String:
	get: return _date
var duration_ms: int:
	get: return _duration_ms
var allow_multitouch: bool:
	get: return _allow_multitouch
var allow_color_only: bool:
	get: return _allow_color_only
var id: String:
	get:
		var capability: String = "multi_touch" if _allow_multitouch else "one_handed"
		if _allow_color_only:
			capability += "_color"
		return "daily:%s:v%d:%d:%s:r%d" % [
			_date, GENERATOR_VERSION, _duration_ms, capability, RULESET_VERSION,
		]


func _init(utc_date: String, duration: int, multitouch: bool = false, color_only: bool = false) -> void:
	_date = utc_date
	_duration_ms = duration
	_allow_multitouch = multitouch
	_allow_color_only = color_only


func configuration() -> RunConfiguration:
	var config := RunConfiguration.new(_duration_ms, _allow_multitouch, false, _allow_color_only,
		&"classic", &"", 0, stable_seed(id))
	config.daily_challenge = self
	return config


func generate(registry: MiniGameRegistry) -> Array[RoundSpec]:
	var sequence: Array[RoundSpec] = []
	if registry == null or not registry.is_valid() or _duration_ms not in RoundDuration.VALUES \
			or not is_canonical_date(_date):
		return sequence
	var pool: Array[MiniGameDefinition] = registry.eligible(
		DIFFICULTY, _allow_multitouch, _duration_ms, _allow_color_only)
	var available: Array[MiniGameDefinition] = []
	for definition: MiniGameDefinition in pool:
		if definition.id in RULESET_GAMES:
			available.append(definition)
	if available.is_empty():
		return sequence
	available.sort_custom(func(a: MiniGameDefinition, b: MiniGameDefinition) -> bool: return String(a.id) < String(b.id))
	var remaining: Array[MiniGameDefinition] = available.duplicate()
	for index: int in ROUND_COUNT:
		if remaining.is_empty():
			remaining.assign(available)
		var slot: String = "%s:%d" % [id, index + 1]
		var selected: int = stable_seed(slot + ":game") % remaining.size()
		sequence.append(RoundSpec.new(remaining.pop_at(selected), stable_seed(slot + ":seed")))
	return sequence


static func stable_seed(key: String) -> int:
	var digest: PackedByteArray = key.sha256_buffer()
	var seed: int = digest[0] & 0x7F
	for index: int in range(1, 8):
		seed = (seed << 8) | digest[index]
	return seed


static func is_canonical_date(value: String) -> bool:
	if value.length() != 10:
		return false
	var parts: PackedStringArray = value.split("-")
	if parts.size() != 3 or not parts[0].is_valid_int() or not parts[1].is_valid_int() 			or not parts[2].is_valid_int():
		return false
	var year: int = int(parts[0])
	var month: int = int(parts[1])
	var date_number: int = int(parts[2])
	if year < 1970 or month < 1 or month > 12 or date_number < 1:
		return false
	var month_lengths: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if year % 4 == 0 and (year % 100 != 0 or year % 400 == 0):
		month_lengths[1] = 29
	if date_number > month_lengths[month - 1]:
		return false
	var timestamp: int = Time.get_unix_time_from_datetime_dict({
		"year": year, "month": month, "day": date_number,
	})
	return ProgressionClock.day(timestamp) == value

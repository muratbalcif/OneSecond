class_name RoundDuration
extends RefCounted

enum Value { ONE_SECOND = 1000, TWO_SECONDS = 2000, THREE_SECONDS = 3000, FOUR_SECONDS = 4000, FIVE_SECONDS = 5000 }

const VALUES: Array[int] = [1000, 2000, 3000, 4000, 5000]
const LABEL_KEYS: Array[StringName] = [
	&"DURATION_ONE_SECOND", &"DURATION_TWO_SECONDS", &"DURATION_THREE_SECONDS",
	&"DURATION_FOUR_SECONDS", &"DURATION_FIVE_SECONDS",
]


static func normalize(value: Variant) -> int:
	if value is int or value is float:
		for duration: int in VALUES:
			if value == duration:
				return duration
	return Value.ONE_SECOND


static func label_key(duration_ms: int) -> StringName:
	return LABEL_KEYS[VALUES.find(normalize(duration_ms))]

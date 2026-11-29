class_name FeedbackEvent
extends RefCounted

enum Kind {
	UI_CLICK, ROUND_READY, ROUND_START, TARGET_HIT, PARTIAL_SUCCESS, ROUND_SUCCESS,
	ROUND_FAILURE, ROUND_TIMEOUT, COMBO_MILESTONE, LEVEL_UP, NEW_RECORD, GAME_OVER, TIME_WARNING,
	LIFE_LOST, LAST_LIFE, SESSION_WARNING, SESSION_COMPLETE, PRACTICE_COMPLETE, PRACTICE_MISS,
}

const NAMES: Array[StringName] = [
	&"ui_click", &"round_ready", &"round_start", &"target_hit", &"partial_success", &"round_success",
	&"round_failure", &"round_timeout", &"combo_milestone", &"level_up", &"new_record", &"game_over", &"time_warning",
	&"round_failure", &"round_failure", &"time_warning", &"game_over", &"round_success", &"round_failure",
]

var kind: Kind
var token: int
var point: Vector2
var strength: int


func _init(event_kind: Kind, round_token: int, position: Vector2, variant: int) -> void:
	kind = event_kind
	token = round_token
	point = position
	strength = variant

class_name ProgressionEvent
extends RefCounted

enum Kind { ROUND_SUCCEEDED, ROUND_FAILED, RUN_COMPLETED, DAILY_CHALLENGE_COMPLETED }

var kind: Kind
var event_id: String
var run_id: String
var round_id: int
var mode_id: StringName
var duration_ms: int
var category_id: StringName
var microgame_id: StringName
var difficulty: int
var score: int
var active_playtime_ms: int
var ruleset_version: int
var personalized: bool
var challenge_id: String
var timestamp: int
var streak: int
var rounds: int
var personal_best: bool

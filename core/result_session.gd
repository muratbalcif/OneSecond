class_name ResultSession
extends RefCounted

## OS-27 local run result lifecycle: provisional game-over → optional continue / double score → finalize.

const SCHEMA_VERSION: int = 1
const CONTINUE_MODES: Array[StringName] = [&"classic", &"survival", &"extreme", &"category_master"]
const BLOCKED_MODES: Array[StringName] = [
	&"zen", &"ranked", &"duel", &"ranked_duel", &"daily", &"practice", &"marathon",
]

var session_id: String = ""
var mode_id: StringName = &"classic"
var duration_ms: int = 1000
var selected_category: StringName = &""
var personalized: bool = false
var allow_multitouch: bool = false
var allow_color_only: bool = true
var practice_difficulty: int = 0
var seed_value: int = 0
var raw_score: int = 0
var rewarded_score: int = 0
var reward_multiplier: int = 1
var continue_used: bool = false
var double_score_used: bool = false
var finalized: bool = false
var run_completed_emitted: bool = false
var failure_reason: StringName = &""
var difficulty: int = 1
var lives: int = 0
var initial_lives: int = 0
var settled_rounds: int = 0
var session_active_ms: int = 0
var active_round_ms: int = 0
var ruleset_version: int = 1
var previous_best: int = -1
var result_token: int = 0
var performance_export: Dictionary = {}
var summary_snapshot: Dictionary = {}
var progression_baseline: Dictionary = {}
## In-process rewarded continue preserves the same casual selection snapshot.
var live_games: Dictionary = {}
var configuration: RunConfiguration


func display_score() -> int:
	return rewarded_score if reward_multiplier > 1 else raw_score


func bonus_score() -> int:
	return maxi(0, rewarded_score - raw_score)


func can_continue(feature_enabled: bool) -> bool:
	if not feature_enabled or finalized or continue_used or double_score_used:
		return false
	if mode_id in BLOCKED_MODES or configuration != null and configuration.daily_challenge != null:
		return false
	return mode_id in CONTINUE_MODES


func can_double_score(feature_enabled: bool) -> bool:
	if not feature_enabled or finalized or double_score_used or raw_score <= 0:
		return false
	if mode_id in BLOCKED_MODES or configuration != null and configuration.daily_challenge != null:
		return false
	return mode_id in CONTINUE_MODES


func apply_double_score() -> bool:
	if double_score_used or finalized or raw_score <= 0:
		return false
	double_score_used = true
	reward_multiplier = 2
	rewarded_score = raw_score * 2
	continue_used = true # Continue is no longer available after double score.
	return true


func mark_continue_used() -> void:
	continue_used = true
	if mode_id == &"survival":
		lives = 1


func to_dict() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"session_id": session_id,
		"mode_id": String(mode_id),
		"duration_ms": duration_ms,
		"selected_category": String(selected_category),
		"personalized": personalized,
		"allow_multitouch": allow_multitouch,
		"allow_color_only": allow_color_only,
		"practice_difficulty": practice_difficulty,
		"seed_value": seed_value,
		"raw_score": raw_score,
		"rewarded_score": rewarded_score,
		"reward_multiplier": reward_multiplier,
		"continue_used": continue_used,
		"double_score_used": double_score_used,
		"finalized": finalized,
		"run_completed_emitted": run_completed_emitted,
		"failure_reason": String(failure_reason),
		"difficulty": difficulty,
		"lives": lives,
		"initial_lives": initial_lives,
		"settled_rounds": settled_rounds,
		"session_active_ms": session_active_ms,
		"active_round_ms": active_round_ms,
		"ruleset_version": ruleset_version,
		"previous_best": previous_best,
		"result_token": result_token,
		"performance_export": performance_export.duplicate(true),
		"summary_snapshot": summary_snapshot.duplicate(true),
		"progression_baseline": progression_baseline.duplicate(true),
	}


static func from_dict(data: Dictionary, run_configuration: RunConfiguration = null) -> ResultSession:
	var session := ResultSession.new()
	if data.is_empty():
		return session
	session.session_id = str(data.get("session_id", ""))
	session.mode_id = StringName(str(data.get("mode_id", "classic")))
	session.duration_ms = int(data.get("duration_ms", 1000))
	session.selected_category = StringName(str(data.get("selected_category", "")))
	session.personalized = bool(data.get("personalized", false))
	session.allow_multitouch = bool(data.get("allow_multitouch", false))
	session.allow_color_only = bool(data.get("allow_color_only", true))
	session.practice_difficulty = int(data.get("practice_difficulty", 0))
	session.seed_value = int(data.get("seed_value", 0))
	session.raw_score = int(data.get("raw_score", 0))
	session.rewarded_score = int(data.get("rewarded_score", session.raw_score))
	session.reward_multiplier = int(data.get("reward_multiplier", 1))
	session.continue_used = bool(data.get("continue_used", false))
	session.double_score_used = bool(data.get("double_score_used", false))
	session.finalized = bool(data.get("finalized", false))
	session.run_completed_emitted = bool(data.get("run_completed_emitted", false))
	session.failure_reason = StringName(str(data.get("failure_reason", "")))
	session.difficulty = int(data.get("difficulty", 1))
	session.lives = int(data.get("lives", 0))
	session.initial_lives = int(data.get("initial_lives", 0))
	session.settled_rounds = int(data.get("settled_rounds", 0))
	session.session_active_ms = int(data.get("session_active_ms", 0))
	session.active_round_ms = int(data.get("active_round_ms", 0))
	session.ruleset_version = int(data.get("ruleset_version", 1))
	session.previous_best = int(data.get("previous_best", -1))
	session.result_token = int(data.get("result_token", 0))
	var performance: Variant = data.get("performance_export", {})
	session.performance_export = performance if performance is Dictionary else {}
	var summary: Variant = data.get("summary_snapshot", {})
	session.summary_snapshot = summary if summary is Dictionary else {}
	var baseline: Variant = data.get("progression_baseline", {})
	session.progression_baseline = baseline if baseline is Dictionary else {}
	session.configuration = run_configuration
	if session.configuration == null:
		session.configuration = RunConfiguration.new(
			session.duration_ms, session.allow_multitouch, session.personalized, session.allow_color_only,
			session.mode_id, session.selected_category, session.practice_difficulty, session.seed_value)
	return session

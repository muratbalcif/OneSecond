class_name RunConfigurationSnapshot
extends RefCounted

const RULESET_VERSION: int = 1

var _daily_challenge: DailyChallenge
var daily_challenge: DailyChallenge:
	get: return _daily_challenge
	set(_value): pass

var _practice_difficulty: int
var _practice_game: StringName
var practice_game: StringName:
	get: return _practice_game
	set(_value): pass
var _seed: int
var practice_difficulty: int:
	get: return _practice_difficulty
	set(_value): pass
var seed: int:
	get: return _seed
	set(_value): pass
var ruleset_version: int:
	get: return RULESET_VERSION
	set(_value): pass
var _session_duration_ms: int
var _initial_lives: int
var _record_eligible: bool
var _difficulty_policy: StringName
var record_eligible: bool:
	get: return _record_eligible
	set(_value): pass
var session_duration_ms: int:
	get: return _session_duration_ms
	set(_value): pass
var initial_lives: int:
	get: return _initial_lives
	set(_value): pass
var difficulty_policy: StringName:
	get: return _difficulty_policy
	set(_value): pass

var _mode_id: StringName
var _selected_category: StringName
var mode_id: StringName:
	get: return _mode_id
	set(_value): pass
var selected_category: StringName:
	get: return _selected_category
	set(_value): pass
var _duration_ms: int
var _allow_multitouch: bool
var _personalized: bool
var _allow_color_only: bool

var duration_ms: int:
	get: return _duration_ms
	set(_value): pass

var allow_multitouch: bool:
	get: return _allow_multitouch
	set(_value): pass

var personalized: bool:
	get: return _personalized
	set(_value): pass

var allow_color_only: bool:
	get: return _allow_color_only
	set(_value): pass


func _init(duration: int, multitouch: bool, practice: bool, color_only: bool, mode: StringName = &"classic", category: StringName = &"", practice_level: int = 0, run_seed: int = 0, challenge: DailyChallenge = null, game: StringName = &"") -> void:
	_daily_challenge = challenge
	_practice_game = game
	_practice_difficulty = practice_level
	_seed = run_seed
	_mode_id = mode
	_selected_category = category
	_duration_ms = 1000 if mode == &"extreme" else RoundDuration.normalize(duration)
	_allow_multitouch = multitouch
	_personalized = mode == &"zen" or (practice and mode == &"classic")
	_allow_color_only = color_only

	var definition: GameModeDefinition = GameModeRegistry.by_id(_mode_id)
	if definition != null:
		_session_duration_ms = definition.session_duration_ms
		_initial_lives = definition.initial_lives
		_record_eligible = definition.record_eligible and not _personalized and challenge == null
	_difficulty_policy = &"fixed_practice" if _practice_difficulty > 0 else (&"adaptive" if _personalized else &"competitive")

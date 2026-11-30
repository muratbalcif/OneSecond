class_name ProgressionRules
extends Resource

@export var maximum_level: int = 100
@export var base_level_xp: int = 100
@export var linear_level_xp: int = 25
@export var quadratic_level_xp: int = 5
@export var competitive_round_xp: int = 5
@export var competitive_run_xp: int = 20
@export var zen_round_xp: int = 2
@export var zen_rounds_per_day: int = 25
@export var daily_completion_xp: int = 150
@export var weekly_completion_xp: int = 500
@export var mission_duration_ms: int = 3000
@export var streak_xp: Dictionary[int, int]
@export var achievements: Array[Dictionary]
@export var missions: Array[Dictionary]
@export var weekly_objectives: Array[Dictionary]
@export var level_entitlements: Dictionary[int, String]
@export var streak_entitlements: Dictionary[int, String]

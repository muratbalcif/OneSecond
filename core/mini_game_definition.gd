class_name MiniGameDefinition
extends Resource

enum InputType { TAP, SWIPE, DRAG, MULTITOUCH, HOLD_RELEASE }

@export var id: StringName
@export var category: StringName
@export_range(1, 10) var minimum_difficulty: int = 1
@export_range(1, 10) var maximum_difficulty: int = 10
@export var input_type: InputType = InputType.TAP
@export_range(1, 10000) var time_limit_ms: int = RoundTimer.DEFAULT_DURATION_MS
@export_range(0, 3000) var minimum_preview_ms: int = 0
@export var minimum_duration_ms: int = 1000
@export var maximum_duration_ms: int = 5000
@export var requires_color_discrimination: bool = false
@export var scene: PackedScene


func is_valid() -> bool:
	return id != &"" and category != &"" and scene != null and scene.can_instantiate() and time_limit_ms > 0 \
		and minimum_difficulty > 0 and maximum_difficulty >= minimum_difficulty \
		and minimum_duration_ms in RoundDuration.VALUES and maximum_duration_ms in RoundDuration.VALUES \
		and minimum_duration_ms <= maximum_duration_ms

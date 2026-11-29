class_name FeedbackHapticConfig
extends Resource

@export_range(10, 250) var minimum_gap_ms: int = 85
@export_range(10, 80) var absolute_gap_ms: int = 24
@export var durations_ms: Dictionary[StringName, int] = {
	&"light": 12,
	&"medium": 20,
	&"success": 25,
	&"failure": 44,
	&"warning": 16,
	&"combo": 31,
	&"record": 38,
}

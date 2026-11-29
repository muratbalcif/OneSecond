class_name FeedbackAudioConfig
extends Resource

const CUES: Array[StringName] = [
	&"ui_click", &"round_ready", &"round_go", &"target_hit", &"partial_success",
	&"round_success", &"round_failure", &"round_timeout", &"time_warning", &"combo_small",
	&"combo_large", &"level_up", &"new_record", &"game_over",
]

const MUSIC_STATES: Array[StringName] = [&"menu", &"gameplay", &"game_over"]

@export_range(1, 8) var effect_voice_count: int = 5
@export_range(0.05, 1.5) var music_fade_seconds: float = 0.22
@export_range(0, 2000) var warning_cooldown_ms: int = 420
@export_range(0, 100) var repeat_cooldown_ms: int = 35
@export_range(-20.0, 0.0) var voice_gain_db: float = -6.0
@export_range(-20.0, 0.0) var music_gain_db: float = -8.0

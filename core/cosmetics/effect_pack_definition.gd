class_name EffectPackDefinition
extends Resource

@export var pack_id: String = ""
@export_enum("RIPPLE", "STAR", "ELECTRIC", "CONFETTI", "DUST", "PIXEL", "FIREWORK", "ICE", "SPARK", "SOFT") var renderer_style: int = 0
@export_range(0.05, 1.0, 0.01) var duration_seconds: float = 0.32
@export_range(0, 32, 1) var maximum_particles: int = 12
@export var supported_events: PackedStringArray = PackedStringArray(["target_hit", "round_success", "round_failure", "combo_milestone", "level_up", "personal_best", "achievement", "reward_claim"])


func particle_count(reduced_motion: bool, low_performance: bool) -> int:
	if reduced_motion:
		return 0
	return mini(maximum_particles, 6 if low_performance else maximum_particles)

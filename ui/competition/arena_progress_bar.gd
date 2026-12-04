class_name ArenaProgressBar
extends ProgressBar


func _ready() -> void:
	show_percentage = false
	custom_minimum_size.y = ArenaDesignTokens.PROGRESS_BAR_HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_styles(0.0)


func configure(earned: int, required: int, animate: bool = true) -> void:
	max_value = maxi(1, required)
	var target: float = clampf(float(earned), 0.0, max_value)
	_apply_styles(target / max_value)
	if animate and not SettingsService.reduced_motion:
		value = 0.0
		var tween := create_tween()
		tween.tween_property(self, "value", target, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		value = target


func _apply_styles(ratio: float) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = ArenaDesignTokens.SEASON_TRACK
	track.set_corner_radius_all(999)
	var fill := StyleBoxFlat.new()
	fill.bg_color = ArenaDesignTokens.SEASON_FILL.lerp(ArenaDesignTokens.PRIMARY_LIGHT, clampf(ratio, 0.0, 1.0) * 0.25)
	fill.set_corner_radius_all(999)
	add_theme_stylebox_override("background", track)
	add_theme_stylebox_override("fill", fill)

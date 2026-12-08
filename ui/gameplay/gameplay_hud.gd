class_name GameplayHUD
extends VBoxContainer

var stats := HBoxContainer.new()
var timer := CircularTimer.new()
var score := Label.new()
var combo := ComboIndicator.new()
var animation := ScoreAnimation.new()
var _feedback := CountdownFeedback.new()


func _ready() -> void:
	name = "GameplayHUD"
	mouse_filter = MOUSE_FILTER_IGNORE
	stats.mouse_filter = MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation", ArenaPremiumTheme.px(6))
	add_theme_constant_override("separation", ArenaPremiumTheme.px(3))
	add_child(stats)


func mount_score(layer: Control) -> void:
	score.name = "Score"
	score.size_flags_horizontal = SIZE_EXPAND_FILL
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score.mouse_filter = MOUSE_FILTER_IGNORE
	score.add_theme_font_size_override("font_size", DesignTokens.SCORE)
	ArcadeTypography.use_tabular(score)
	stats.add_child(score)
	stats.add_child(combo)
	animation.attach(layer, score)
	display_score(0, 0)


func display_score(points: int, streak: int) -> void:
	score.text = str(points)
	score.accessibility_name = tr("GAMEPLAY_SCORE") % points
	combo.display(streak)


func display_time(round_id: int, total_ms: int, remaining_ms: int, phase: GameState.Phase) -> void:
	timer.display(total_ms, remaining_ms, phase, not SettingsService.reduced_motion)
	if _feedback.should_warn(round_id, total_ms, remaining_ms, phase,
			SaveService.store.time_warnings and SaveService.store.haptics and not SettingsService.reduced_motion):
		HapticService.pulse(18)

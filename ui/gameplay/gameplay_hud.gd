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
	stats.name = "GameplayStats"
	var score_column := _column("ScoreStat")
	score_column.add_child(heading("HUD_SCORE", "★", Color("#C88BFF")))
	score.name = "Score"
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score.custom_minimum_size.y = ArenaPremiumTheme.px(36)
	score.mouse_filter = MOUSE_FILTER_IGNORE
	score.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(28))
	ArcadeTypography.use_tabular(score)
	score_column.add_child(score)
	_divider()
	combo.size_flags_horizontal = SIZE_EXPAND_FILL
	stats.add_child(combo)
	var combo_heading := heading("GAMEPLAY_COMBO_LABEL")
	combo.add_child(combo_heading)
	combo.move_child(combo_heading, 0)
	animation.attach(layer, score)
	display_score(0, 0)


func mount_lives(indicators: LifeIndicators) -> void:
	_divider()
	var lives_column := _column("LivesStat")
	lives_column.add_child(heading("GAMEPLAY_LIVES_LABEL", "♥", Color("#FF4C91")))
	indicators.size_flags_horizontal = SIZE_SHRINK_CENTER
	lives_column.add_child(indicators)


func _column(column_name: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = column_name
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	stats.add_child(column)
	return column


func _divider() -> void:
	var line := ColorRect.new()
	line.color = Color("#8986BA60")
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.custom_minimum_size = Vector2(2, ArenaPremiumTheme.px(40))
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	stats.add_child(line)


static func heading(key: String, symbol: String = "", tint: Color = Color.WHITE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.y = ArenaPremiumTheme.px(29)
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(5))
	if symbol.is_empty():
		row.add_child(ArenaPremiumTheme.icon("home_flame", 19))
	else:
		var icon := Label.new()
		icon.text = symbol
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(21))
		icon.add_theme_color_override("font_color", tint)
		row.add_child(icon)
	var caption := Label.new()
	caption.text = key
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(14))
	caption.add_theme_color_override("font_color", Color("#DAD9F1"))
	row.add_child(caption)
	return row


func display_score(points: int, streak: int) -> void:
	score.text = str(points)
	score.accessibility_name = tr("GAMEPLAY_SCORE") % points
	combo.display(streak)


func display_time(round_id: int, total_ms: int, remaining_ms: int, phase: GameState.Phase) -> void:
	timer.display(total_ms, remaining_ms, phase, not SettingsService.reduced_motion)
	_feedback.update(round_id, total_ms, remaining_ms, phase)



static func background() -> Color:
	if SettingsService.high_contrast:
		return Color("#090A11")
	if CosmeticService.loadout.theme_id == "theme_original":
		return Color("#0C1022")
	return CosmeticService.background_color()

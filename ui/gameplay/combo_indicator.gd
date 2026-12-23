class_name ComboIndicator
extends VBoxContainer

const HOT := Color("#FF8A3D")
const BLAZING := Color("#FF5C9A")

var _number: Label
var _streak: int


func _ready() -> void:
	name = "Combo"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	_number = Label.new()
	_number.mouse_filter = MOUSE_FILTER_IGNORE
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_number.custom_minimum_size.y = ArenaPremiumTheme.px(36)
	_number.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(28))
	ArcadeTypography.use_tabular(_number)
	add_child(_number)
	display(0)


func display(streak: int) -> void:
	_number.text = "×%d" % streak
	accessibility_name = tr("GAMEPLAY_COMBO") % streak
	_number.add_theme_color_override("font_color", tone(streak))
	if streak > _streak and streak >= 2:
		ScoreAnimation.pop(_number, 1.3 if streak % 5 == 0 else 1.15)
	_streak = streak


## Quiet at zero, then warmer as the run holds (the 5 and 10 combo milestones).
static func tone(streak: int) -> Color:
	if streak <= 0:
		return DesignTokens.TEXT_SECONDARY
	return CircularTimer.AMBER if streak < 5 else HOT if streak < 10 else BLAZING

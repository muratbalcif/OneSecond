class_name ComboIndicator
extends HBoxContainer

var _number: Label


func _ready() -> void:
	name = "Combo"
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", ArenaPremiumTheme.px(3))
	add_child(ArenaPremiumTheme.icon("home_flame", 19))
	_number = Label.new()
	_number.mouse_filter = MOUSE_FILTER_IGNORE
	_number.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(17))
	_number.add_theme_color_override("font_color", CircularTimer.AMBER)
	ArcadeTypography.use_tabular(_number)
	add_child(_number)
	display(0)


func display(streak: int) -> void:
	_number.text = "×%d" % streak
	accessibility_name = tr("GAMEPLAY_COMBO") % streak

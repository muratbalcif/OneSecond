class_name ComboIndicator
extends VBoxContainer

var _number: Label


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
	_number.add_theme_color_override("font_color", CircularTimer.AMBER)
	ArcadeTypography.use_tabular(_number)
	add_child(_number)
	display(0)


func display(streak: int) -> void:
	_number.text = "×%d" % streak
	accessibility_name = tr("GAMEPLAY_COMBO") % streak

class_name ArcadeSwitch
extends CheckButton


func _ready() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, DesignTokens.TOUCH)
	add_theme_constant_override("h_separation", DesignTokens.SWITCH_GAP)
	# CheckButton inherits Button.icon_max_width (56), which would shrink the switch art.
	add_theme_constant_override("icon_max_width", 128)
	add_theme_font_size_override("font_size", DesignTokens.BODY)
	add_theme_icon_override("checked", preload("res://assets/icons/switch_on.svg"))
	add_theme_icon_override("unchecked", preload("res://assets/icons/switch_off.svg"))

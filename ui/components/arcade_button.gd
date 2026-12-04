class_name ArcadeButton
extends Button

@export var primary: bool = false


func _ready() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, DesignTokens.TOUCH)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, DesignTokens.BODY))
	if primary:
		theme_type_variation = &"PrimaryButton"
	else:
		theme_type_variation = &"ArcadeButton"
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

class_name LeaderboardHeader
extends HBoxContainer

signal back_pressed
signal refresh_pressed


func _ready() -> void:
	add_theme_constant_override("separation", ArenaDesignTokens.HEADER_SPACING)
	custom_minimum_size.y = ArenaDesignTokens.ICON_BUTTON_SIZE
	add_child(_icon_button(ArcadeIcons.texture(&"back"), "ACTION_MENU", func() -> void: back_pressed.emit()))
	var title := Label.new()
	title.text = "OS19_LEADERBOARDS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_override("font", ArenaDesignTokens.bold(title))
	title.add_theme_font_size_override("font_size", ArenaDesignTokens.SCREEN_TITLE)
	title.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	add_child(title)
	add_child(_icon_button(ArcadeIcons.texture(&"restart"), "OS19_REFRESH",
		func() -> void: refresh_pressed.emit()))


func _icon_button(icon: Texture2D, key: String, run: Callable) -> Button:
	var button := Button.new()
	button.flat = true
	button.icon = icon
	button.expand_icon = true
	button.custom_minimum_size = Vector2(ArenaDesignTokens.ICON_BUTTON_SIZE, ArenaDesignTokens.ICON_BUTTON_SIZE)
	button.add_theme_constant_override("icon_max_width", 48)
	button.tooltip_text = tr(key)
	button.accessibility_name = button.tooltip_text
	button.pressed.connect(run)
	return button

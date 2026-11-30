class_name ProgressionWidgets
extends RefCounted


static func text(parent: Container, message: String, size: int = DesignTokens.BODY,
		color: Color = DesignTokens.TEXT_PRIMARY) -> Label:
	var item := Label.new()
	item.text = message
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", size)
	if not SettingsService.high_contrast or color == DesignTokens.TEXT_PRIMARY:
		item.add_theme_color_override("font_color", color)
	parent.add_child(item)
	return item


static func action(parent: Container, key: String, run: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = key
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.add_theme_font_size_override("font_size", DesignTokens.BODY)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if primary:
		item.theme_type_variation = &"PrimaryButton"
	item.pressed.connect(run)
	parent.add_child(item)
	return item


static func card(parent: Container, title: String = "") -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"StatCard"
	parent.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)
	if not title.is_empty():
		text(body, title, DesignTokens.HEADING)
	return body


static func meter(parent: Container, progress: int, target: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 20
	bar.show_percentage = false
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#484B5D") if SettingsService.high_contrast else DesignTokens.SURFACE_ELEVATED
	track.set_corner_radius_all(10)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color.WHITE if SettingsService.high_contrast else DesignTokens.PRIMARY
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	bar.max_value = maxi(1, target)
	bar.value = clampi(progress, 0, maxi(1, target))
	parent.add_child(bar)
	return bar


static func avatar(parent: Container, id: String) -> void:
	var portrait := ProfileAvatar.new()
	portrait.avatar_id = id
	parent.add_child(portrait)

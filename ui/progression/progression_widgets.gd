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
	var item := ArcadeButton.new()
	item.text = key
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.add_theme_font_size_override("font_size", DesignTokens.BODY)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	item.primary = primary
	item.pressed.connect(run)
	parent.add_child(item)
	return item


static func card(parent: Container, title: String = "") -> VBoxContainer:
	var panel := ArcadeCard.new()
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


## Splits a translated "Label · %d" format so the label and the value can be styled apart.
static func split_stat(format: String, value: Variant) -> PackedStringArray:
	var at: int = format.find("%")
	if at < 0:
		return PackedStringArray([format, ""])
	var title: String = format.left(at).strip_edges().trim_suffix("·").trim_suffix(":").strip_edges()
	return PackedStringArray([title, format.substr(at) % value])


static func stat_tile(parent: Container, format: String, value: Variant, icon: StringName, tone: Color, bold: Font) -> PanelContainer:
	var parts: PackedStringArray = split_stat(format, value)
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.accessibility_name = format % value
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#161B2E") if tone == DesignTokens.TEXT_PRIMARY else Color("#2A2618")
	style.border_color = Color("#2C3452") if tone == DesignTokens.TEXT_PRIMARY else Color(DesignTokens.REWARD, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(28)
	style.set_content_margin_all(20)
	tile.add_theme_stylebox_override("panel", style)
	parent.add_child(tile)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	tile.add_child(row)
	row.add_child(art("res://assets/missions/%s.svg" % icon, 64))
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var amount := Label.new()
	amount.text = parts[1]
	amount.add_theme_font_override("font", bold)
	amount.add_theme_font_size_override("font_size", 56)
	amount.add_theme_color_override("font_color", tone)
	amount.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ArcadeTypography.use_tabular(amount)
	lines.add_child(amount)
	var caption := Label.new()
	caption.text = parts[0]
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 30)
	caption.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	lines.add_child(caption)
	return tile


static func pill(parent: Container, message: String, tone: Color) -> Label:
	var pill := Label.new()
	pill.text = message
	pill.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	pill.add_theme_font_size_override("font_size", 34)
	pill.add_theme_color_override("font_color", tone)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tone, 0.14)
	style.border_color = Color(tone, 0.45)
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	pill.add_theme_stylebox_override("normal", style)
	parent.add_child(pill)
	return pill


static func art(path: String, edge: int) -> TextureRect:
	var art := TextureRect.new()
	art.texture = load(path) as Texture2D
	art.custom_minimum_size = Vector2(edge, edge)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art

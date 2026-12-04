class_name HubWidgets
extends RefCounted

## Shared home / competition hub chrome matching the mobile mockups.


static func bold_font(host: Control) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = host.get_theme_default_font()
	bold.variation_embolden = 0.9
	return bold


static func chevron(parent: Container, tone: Color = DesignTokens.TEXT_SECONDARY) -> TextureRect:
	var art := TextureRect.new()
	art.texture = ArcadeIcons.texture(&"back")
	art.flip_h = true
	art.custom_minimum_size = Vector2(40, 40)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.modulate = tone
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	return art


static func icon_rect(texture: Texture2D, edge: float, tone: Color = Color.WHITE) -> TextureRect:
	var art := TextureRect.new()
	art.texture = texture
	art.custom_minimum_size = Vector2(edge, edge)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.modulate = tone
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


static func panel_style(bg: Color, border: Color, radius: int = 28, margin: int = 28,
		glow: Color = Color(0, 0, 0, 0), glow_size: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	if glow_size > 0:
		style.shadow_color = glow
		style.shadow_size = glow_size
	return style


static func hit_button(host: Control, key: String, run: Callable) -> Button:
	var hit := Button.new()
	hit.text = key
	hit.flat = true
	hit.focus_mode = Control.FOCUS_ALL
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		hit.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.pressed.connect(run)
	host.add_child(hit)
	return hit


static func row_tile(parent: Container, title_key: String, art: Texture2D, tone: Color,
		run: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 168
	card.add_theme_stylebox_override("panel", panel_style(Color("#12182B"), Color(tone, 0.85), 28, 24,
		Color(tone, 0.22), 18))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(icon_rect(art, 72, Color.WHITE))
	var title := Label.new()
	title.text = title_key
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	chevron(row, tone)
	hit_button(card, title_key, run)
	return card


static func banner(parent: Container, title_key: String, body_key: String, art: Texture2D,
		tone: Color, run: Callable, watermark: Texture2D = null) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 176
	card.clip_contents = true
	card.add_theme_stylebox_override("panel", panel_style(Color("#141226"), Color(tone, 0.9), 30, 26,
		Color(tone, 0.28), 22))
	parent.add_child(card)
	if watermark != null:
		var mark := TextureRect.new()
		mark.texture = watermark
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.modulate = Color(1, 1, 1, 0.12)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		mark.custom_minimum_size = Vector2(160, 160)
		mark.offset_left = -180
		mark.offset_right = -20
		mark.offset_top = -80
		mark.offset_bottom = 80
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(icon_rect(art, 78, tone))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 6)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var title := Label.new()
	title.text = title_key
	title.add_theme_font_override("font", bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING - 2)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(title)
	var body := Label.new()
	body.text = body_key
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", DesignTokens.BODY)
	body.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(body)
	chevron(row, tone)
	hit_button(card, title_key, run)
	return card


static func hero_cta(parent: Container, title_key: String, body_key: String, art: Texture2D,
		fill: Color, ink: Color, run: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 188
	card.add_theme_stylebox_override("panel", panel_style(fill, fill.lightened(0.18), 32, 28,
		Color(fill, 0.42), 28))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(icon_rect(art, 88, ink))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 6)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var title := Label.new()
	title.text = title_key
	title.add_theme_font_override("font", bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	title.add_theme_color_override("font_color", ink)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(title)
	var body := Label.new()
	body.text = body_key
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", DesignTokens.BODY)
	body.add_theme_color_override("font_color", Color(ink, 0.72))
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(body)
	chevron(row, ink)
	hit_button(card, title_key, run)
	return card


static func gradient_hero(parent: Container, title_key: String, body_key: String, art: Texture2D,
		run: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 220
	card.clip_contents = true
	card.add_theme_stylebox_override("panel", panel_style(Color("#5B3CFF"), Color("#9B7CFF"), 32, 28,
		Color(0.45, 0.3, 1.0, 0.4), 30))
	parent.add_child(card)
	var wash := ColorRect.new()
	wash.color = Color("#A855F7", 0.55)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.anchor_left = 0.42
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(icon_rect(art, 110, Color.WHITE))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 8)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var title := Label.new()
	title.text = title_key
	title.add_theme_font_override("font", bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.TITLE - 8)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(title)
	var body := Label.new()
	body.text = body_key
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", DesignTokens.BODY)
	body.add_theme_color_override("font_color", Color(1, 1, 1, 0.86))
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(body)
	chevron(row, Color.WHITE)
	hit_button(card, title_key, run)
	return card


static func module_tile(parent: GridContainer, title_key: String, body_key: String, art: Texture2D,
		tone: Color, enabled: bool, run: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 210)
	card.add_theme_stylebox_override("panel", panel_style(Color("#12182B"), Color(tone, 0.75 if enabled else 0.35),
		26, 22, Color(tone, 0.16 if enabled else 0.0), 14))
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(column)
	column.add_child(icon_rect(art, 56, tone if enabled else DesignTokens.TEXT_SECONDARY))
	var title := Label.new()
	title.text = title_key
	title.add_theme_font_override("font", bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.BODY + 12)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	var body := Label.new()
	body.text = body_key if enabled else "OS19_COMING_SOON"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 16)
	body.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	hit_button(card, title_key, run)
	if not enabled:
		card.modulate = Color(1, 1, 1, 0.72)
	return card


static func status_pill(parent: Container, key: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", panel_style(Color("#1A2034"), DesignTokens.BORDER, 999, 14))
	parent.add_child(pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)
	var mark := Label.new()
	mark.text = "⌁"
	mark.add_theme_font_size_override("font_size", DesignTokens.BODY)
	mark.add_theme_color_override("font_color", DesignTokens.PRIMARY if key == "OS10_ONLINE" else DesignTokens.TEXT_SECONDARY)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	var label := Label.new()
	label.text = key
	label.add_theme_font_size_override("font_size", DesignTokens.BODY)
	label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	return pill


static func sign_in_banner(parent: Container, run: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", panel_style(Color("#171C2E"), Color("#2C3452"), 28, 22))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(icon_rect(ArcadeIcons.texture(&"profile"), 56, DesignTokens.TEXT_SECONDARY))
	var copy := Label.new()
	copy.text = "OS19_SIGN_IN_BANNER"
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_theme_font_size_override("font_size", DesignTokens.BODY)
	copy.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var action := ArcadeButton.new()
	action.text = "OS10_SIGN_IN"
	action.primary = true
	action.custom_minimum_size = Vector2(220, DesignTokens.TOUCH * 0.72)
	action.pressed.connect(run)
	row.add_child(action)
	return card


static func footer_link(parent: Container, title_key: String, art: Texture2D, run: Callable) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 148
	card.add_theme_stylebox_override("panel", panel_style(Color("#141926"), DesignTokens.BORDER, 28, 24))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(icon_rect(art, 56, DesignTokens.TEXT_PRIMARY))
	var title := Label.new()
	title.text = title_key
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	chevron(row)
	hit_button(card, title_key, run)
	return card

class_name AuthWidgets
extends RefCounted

## Reflex Rush auth visual language (register / sign-in / recovery).

const BG: Color = Color("#0B1020")
const SURFACE: Color = Color("#151C32")
const SURFACE_FOCUS: Color = Color("#1B2440")
const BORDER: Color = Color("#8B5CF6")
const BORDER_SOFT: Color = Color("#3A2F66")
const MINT: Color = Color("#48E8B2")
const CYAN: Color = Color("#22D3EE")
const TEXT: Color = Color("#F8FAFC")
const TEXT_DIM: Color = Color("#AAB4CC")
const FIELD_HEIGHT: int = 128
const RADIUS: int = 28
const TITLE_SIZE: int = 52
const HINT_SIZE: int = 32
const LABEL_SIZE: int = 28
const FIELD_SIZE: int = 36
const BUTTON_SIZE: int = 36


static func panel(bg: Color = SURFACE, border: Color = BORDER_SOFT, radius: int = RADIUS, pad: int = 22) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad
	style.content_margin_top = pad
	style.content_margin_right = pad
	style.content_margin_bottom = pad
	return style


static func brand(parent: Container) -> void:
	var logo := TextureRect.new()
	logo.texture = load("res://assets/home/logo.svg") as Texture2D
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0, 120)
	logo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(logo)


static func title_block(parent: Container, title_key: String, hint_key: String) -> void:
	var title := Label.new()
	title.text = title_key
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, TITLE_SIZE))
	title.add_theme_color_override("font_color", TEXT)
	var bold := FontVariation.new()
	bold.base_font = title.get_theme_default_font()
	bold.variation_embolden = 0.7
	title.add_theme_font_override("font", bold)
	parent.add_child(title)
	var hint := Label.new()
	hint.text = hint_key
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, HINT_SIZE))
	hint.add_theme_color_override("font_color", TEXT_DIM)
	parent.add_child(hint)


static func status_label(parent: Container) -> Label:
	var item := Label.new()
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, HINT_SIZE))
	item.add_theme_color_override("font_color", CYAN)
	parent.add_child(item)
	return item


static func labeled_field(parent: Container, label_key: String, placeholder_key: String, max_length: int,
		icon: StringName = &"profile", secret: bool = false) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(wrap)
	var caption := Label.new()
	caption.text = label_key
	caption.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, LABEL_SIZE))
	caption.add_theme_color_override("font_color", TEXT_DIM)
	wrap.add_child(caption)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", panel(SURFACE, BORDER, RADIUS, 18))
	wrap.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var glyph := TextureRect.new()
	glyph.texture = ArcadeIcons.texture(icon)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.custom_minimum_size = Vector2(48, 48)
	glyph.modulate = BORDER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(glyph)
	var field := LineEdit.new()
	field.placeholder_text = placeholder_key
	field.max_length = max_length
	field.secret = secret
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = FIELD_HEIGHT - 36
	field.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, FIELD_SIZE))
	field.add_theme_color_override("font_color", TEXT)
	field.add_theme_color_override("font_placeholder_color", TEXT_DIM)
	field.add_theme_color_override("caret_color", MINT)
	_clear_line_edit_style(field)
	row.add_child(field)
	var trailing := Control.new()
	trailing.custom_minimum_size = Vector2(56, 56)
	row.add_child(trailing)
	return {"wrap": wrap, "field": field, "trailing": trailing, "card": card}


static func attach_valid_mark(trailing: Control) -> TextureRect:
	for child: Node in trailing.get_children():
		child.queue_free()
	var mark := TextureRect.new()
	mark.texture = ArcadeIcons.texture(&"check")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.modulate = MINT
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trailing.add_child(mark)
	return mark


static func attach_toggle(trailing: Control, field: LineEdit) -> Button:
	for child: Node in trailing.get_children():
		child.queue_free()
	var toggle := Button.new()
	toggle.flat = true
	toggle.text = "Aa"
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toggle.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, LABEL_SIZE))
	toggle.add_theme_color_override("font_color", TEXT_DIM)
	toggle.add_theme_color_override("font_hover_color", MINT)
	toggle.pressed.connect(func() -> void:
		field.secret = not field.secret
		toggle.add_theme_color_override("font_color", TEXT_DIM if field.secret else MINT))
	trailing.add_child(toggle)
	return toggle


static func strength_meter(parent: Container) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 10)
	parent.add_child(wrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	wrap.add_child(row)
	var bars: Array[ColorRect] = []
	for _i in 4:
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.color = Color("#2A3249")
		row.add_child(bar)
		bars.append(bar)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, LABEL_SIZE))
	label.add_theme_color_override("font_color", TEXT_DIM)
	wrap.add_child(label)
	return {"bars": bars, "label": label}


static func update_strength(meter: Dictionary, password: String) -> void:
	var score: int = 0
	if password.length() >= 6:
		score = 1
	if password.length() >= 8:
		score = 2
	if password.length() >= 10:
		score = 3
	if password.length() >= 12:
		score = 4
	var colors: Array[Color] = [Color("#F87171"), Color("#FBBF24"), Color("#60A5FA"), MINT]
	var keys: Array[String] = ["OS28_PASSWORD_WEAK", "OS28_PASSWORD_FAIR", "OS28_PASSWORD_GOOD", "OS28_PASSWORD_STRONG"]
	var bars: Array = meter.get("bars", [])
	for index in bars.size():
		var bar: ColorRect = bars[index]
		bar.color = colors[mini(score - 1, 3)] if index < score else Color("#2A3249")
	var label: Label = meter.get("label")
	if label != null:
		label.text = keys[score - 1] if score > 0 else ""
		label.add_theme_color_override("font_color", colors[mini(maxi(score - 1, 0), 3)] if score > 0 else TEXT_DIM)


static func tip_card(parent: Container, message_key: String) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", panel(Color("#16132A"), BORDER, 24, 20))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = ArcadeIcons.texture(&"warning")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(42, 42)
	icon.modulate = BORDER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var copy := Label.new()
	copy.text = message_key
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, HINT_SIZE - 2))
	copy.add_theme_color_override("font_color", TEXT_DIM)
	row.add_child(copy)


static func primary_button(parent: Container, key: String, icon: StringName, run: Callable) -> Button:
	var item := ArcadeButton.new()
	item.text = key
	item.primary = true
	item.icon = ArcadeIcons.texture(icon)
	item.expand_icon = true
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.add_theme_constant_override("icon_max_width", 48)
	item.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, BUTTON_SIZE))
	item.pressed.connect(run)
	_paint_primary(item)
	parent.add_child(item)
	return item


static func outline_button(parent: Container, key: String, icon: StringName, run: Callable) -> Button:
	var item := ArcadeButton.new()
	item.text = key
	item.icon = ArcadeIcons.texture(icon)
	item.expand_icon = true
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.add_theme_constant_override("icon_max_width", 44)
	item.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, BUTTON_SIZE))
	item.pressed.connect(run)
	_paint_outline(item)
	parent.add_child(item)
	return item


static func or_divider(parent: Container) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	row.add_child(_line())
	var label := Label.new()
	label.text = "OS28_OR"
	label.add_theme_font_size_override("font_size", maxi(DesignTokens.FONT_MIN, LABEL_SIZE))
	label.add_theme_color_override("font_color", TEXT_DIM)
	row.add_child(label)
	row.add_child(_line())


static func _line() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color("#2A3249")
	line.custom_minimum_size = Vector2(0, 2)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line


static func _paint_primary(button: Button) -> void:
	var normal := panel(MINT, MINT, 32, 20)
	var hover := panel(Color("#5CF0C0"), MINT, 32, 20)
	var pressed := panel(Color("#3AD4A0"), MINT, 32, 20)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		button.add_theme_color_override("font%s_color" % state, Color("#0B1020"))
		button.add_theme_color_override("icon%s_color" % state, Color("#0B1020"))


static func _paint_outline(button: Button) -> void:
	var normal := panel(Color(SURFACE.r, SURFACE.g, SURFACE.b, 0.55), BORDER, 32, 20)
	var hover := panel(SURFACE_FOCUS, BORDER, 32, 20)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
		button.add_theme_color_override("font%s_color" % state, TEXT)
		button.add_theme_color_override("icon%s_color" % state, BORDER)


static func _clear_line_edit_style(field: LineEdit) -> void:
	var empty := StyleBoxEmpty.new()
	for key: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(key, empty)

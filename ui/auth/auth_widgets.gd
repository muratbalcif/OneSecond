class_name AuthWidgets
extends RefCounted

## Reflex Rush auth visual language shared by sign in, register, recovery, reset and account pages
## (sign-in reference): Main Menu pill bar, wordmark + neon gamepad brand, neon pill fields with outlined glyphs,
## eye toggle, mint primary CTA, purple/cyan outline buttons. Logical sizes (390 pt) via ArenaPremiumTheme.px.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const ART: String = "res://assets/auth/"
const BG: Color = Color("#0B1020")
const SURFACE: Color = Color("#151B30")
const SURFACE_FOCUS: Color = Color("#1B2440")
const BORDER: Color = Color("#8B5CF6")
const BORDER_SOFT: Color = Color("#3A2F66")
const MINT: Color = Color("#5CF2C2")
const CYAN: Color = Color("#22D3EE")
const PURPLE_LIGHT: Color = Color("#C4B5FD")
const TEXT: Color = Color("#F5F7FF")
const TEXT_DIM: Color = Color("#A8B2CC")
## Physical sizes kept for older callers (account pages); new code uses logical sizes below.
const FIELD_HEIGHT: int = 128
const RADIUS: int = 28
const TITLE_SIZE: int = 52
const HINT_SIZE: int = 32
const LABEL_SIZE: int = 28
const FIELD_SIZE: int = 36
const BUTTON_SIZE: int = 36
## Field glyphs: ArcadeIcons names callers pass → outlined auth art.
const GLYPHS: Dictionary[StringName, String] = {&"profile": "user", &"settings": "lock", &"warning": "key",
	&"play": "", &"challenges": "gamepad", &"home": "home", &"back": "back"}


static func art(id: String) -> Texture2D:
	return load(ART + id + ".svg") as Texture2D


static func glyph(icon: StringName) -> Texture2D:
	if icon == &"envelope":
		return T.texture("envelope")
	var id: String = GLYPHS.get(icon, "")
	return art(id) if not id.is_empty() else ArcadeIcons.texture(icon)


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


## Rounded bar: back arrow on the left, "⌂ Main Menu" centred (the reference header).
static func header_bar(parent: Container, back: Callable, menu: Callable) -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "HeaderBar"
	var face := StyleBoxFlat.new()
	face.bg_color = Color(SURFACE, 0.75)
	face.border_color = Color("#3A4275")
	face.set_border_width_all(maxi(2, T.px(1)))
	face.set_corner_radius_all(T.px(16))
	face.content_margin_left = T.px(4)
	face.content_margin_right = T.px(4)
	bar.add_theme_stylebox_override("panel", face)
	parent.add_child(bar)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var back_button := _icon_button("Back", art("back"), "ACTION_BACK", TEXT, 22.0)
	back_button.pressed.connect(back)
	row.add_child(back_button)
	var home := Button.new()
	home.name = "MainMenu"
	home.text = "ACTION_MENU"
	home.flat = true
	home.focus_mode = Control.FOCUS_ALL
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home.custom_minimum_size.y = T.px(46)
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		home.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	# Icon and caption centred together (Godot pins button icons to an edge).
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var caption := HBoxContainer.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_constant_override("separation", T.px(8))
	center.add_child(caption)
	var house: TextureRect = T.icon("", 18, TEXT)
	house.texture = art("home")
	caption.add_child(house)
	caption.add_child(T.label(home, "ACTION_MENU", 16.0, TEXT, 0.8))
	home.pressed.connect(menu)
	row.add_child(home)
	var balance := Control.new()
	balance.custom_minimum_size.x = back_button.custom_minimum_size.x
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(balance)
	return bar


## Wordmark over the neon gamepad with light streaks behind.
static func brand(parent: Container) -> void:
	var stage := Control.new()
	stage.name = "Brand"
	stage.custom_minimum_size.y = T.px(128)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stage)
	var streaks := TextureRect.new()
	streaks.texture = art("streaks")
	streaks.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	streaks.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	streaks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(streaks)
	streaks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	stage.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for spec: Array in [["Wordmark", "res://assets/home/logo.svg", 62.0], ["Gamepad", "res://assets/onboarding/gamepad.svg", 58.0]]:
		var image := TextureRect.new()
		image.name = spec[0]
		image.texture = load(spec[1]) as Texture2D
		image.custom_minimum_size.y = T.px(spec[2])
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(image)


static func title_block(parent: Container, title_key: String, hint_key: String) -> void:
	var title: Label = T.label(parent, title_key, 28.0, TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(title)
	var hint: Label = T.label(parent, hint_key, 14.0, TEXT_DIM)
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(hint)


static func status_label(parent: Container) -> Label:
	var item: Label = T.label(parent, "", 13.5, CYAN, 0.6)
	item.name = "Status"
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


static func _field_face(focused: bool) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = Color(SURFACE, 0.9) if not focused else SURFACE_FOCUS
	face.border_color = Color(BORDER, 0.85) if not focused else CYAN
	face.set_border_width_all(maxi(2, T.px(1.2)))
	face.set_corner_radius_all(T.px(16))
	face.shadow_color = Color(BORDER if not focused else CYAN, 0.28)
	face.shadow_size = T.px(5)
	face.content_margin_left = T.px(14)
	face.content_margin_right = T.px(8)
	return face


## Neon pill input: glyph, field (the label key is the placeholder and accessibility name), trailing slot.
static func labeled_field(parent: Container, label_key: String, placeholder_key: String, max_length: int,
		icon: StringName = &"profile", secret: bool = false) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.name = "Field_" + label_key
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(wrap)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = T.px(52)
	card.add_theme_stylebox_override("panel", _field_face(false))
	wrap.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(10))
	card.add_child(row)
	var mark := TextureRect.new()
	mark.name = "Glyph"
	mark.texture = glyph(icon)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2.ONE * T.px(22)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.modulate = PURPLE_LIGHT
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	var field := LineEdit.new()
	field.name = "Input"
	field.placeholder_text = placeholder_key
	field.accessibility_name = TranslationServer.translate(label_key)
	field.max_length = max_length
	field.secret = secret
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = T.px(48)
	field.add_theme_font_size_override("font_size", T.px(16))
	field.add_theme_color_override("font_color", TEXT)
	field.add_theme_color_override("font_placeholder_color", Color(TEXT_DIM, 0.85))
	field.add_theme_color_override("caret_color", MINT)
	_clear_line_edit_style(field)
	field.focus_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", _field_face(true))
		mark.modulate = CYAN)
	field.focus_exited.connect(func() -> void:
		card.add_theme_stylebox_override("panel", _field_face(false))
		mark.modulate = PURPLE_LIGHT)
	row.add_child(field)
	# The whole pill opens the keyboard, not just the text area.
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			field.edit())
	var trailing := Control.new()
	trailing.name = "Trailing"
	trailing.custom_minimum_size = Vector2.ONE * T.px(40)
	trailing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(trailing)
	return {"wrap": wrap, "field": field, "trailing": trailing, "card": card}


## Catches typing slips only; the server checks the address and the emailed link proves it.
static func email_ok(address: String) -> bool:
	return address.contains("@") and not address.contains(" ")


static func attach_valid_mark(trailing: Control) -> TextureRect:
	for child: Node in trailing.get_children():
		child.queue_free()
	var mark := TextureRect.new()
	mark.name = "Valid"
	mark.texture = load("res://assets/achievements/ach_status_done.svg") as Texture2D
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trailing.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.offset_left = T.px(9)
	mark.offset_top = T.px(9)
	mark.offset_right = -T.px(9)
	mark.offset_bottom = -T.px(9)
	mark.modulate = MINT
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mark


## Eye toggle: shows/hides the password.
static func attach_toggle(trailing: Control, field: LineEdit) -> Button:
	for child: Node in trailing.get_children():
		child.queue_free()
	var toggle := _icon_button("ShowPassword", art("eye"), "OS28_PASSWORD", PURPLE_LIGHT, 20.0)
	toggle.focus_mode = Control.FOCUS_NONE
	trailing.add_child(toggle)
	toggle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toggle.pressed.connect(func() -> void:
		field.secret = not field.secret
		toggle.icon = art("eye" if field.secret else "eye_off")
		for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			toggle.add_theme_color_override("icon_%s_color" % state, PURPLE_LIGHT if field.secret else MINT))
	return toggle


static func strength_meter(parent: Container) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.name = "Strength"
	wrap.add_theme_constant_override("separation", T.px(4))
	parent.add_child(wrap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(6))
	wrap.add_child(row)
	var bars: Array[Panel] = []
	for _i in 4:
		var bar := Panel.new()
		bar.custom_minimum_size = Vector2(0, T.px(5))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_theme_stylebox_override("panel", _bar_face(Color("#2A3249")))
		row.add_child(bar)
		bars.append(bar)
	var label: Label = T.label(parent, "", 12.5, TEXT_DIM, 0.6)
	label.visible = false
	wrap.add_child(label)
	return {"bars": bars, "label": label}


static func _bar_face(color: Color) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = color
	face.set_corner_radius_all(T.px(3))
	return face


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
	var colors: Array[Color] = [Color("#FF4D8D"), Color("#FBBF24"), CYAN, MINT]
	var keys: Array[String] = ["OS28_PASSWORD_WEAK", "OS28_PASSWORD_FAIR", "OS28_PASSWORD_GOOD", "OS28_PASSWORD_STRONG"]
	var bars: Array = meter.get("bars", [])
	for index in bars.size():
		var bar: Panel = bars[index]
		bar.add_theme_stylebox_override("panel", _bar_face(colors[mini(score - 1, 3)] if index < score else Color("#2A3249")))
	var label: Label = meter.get("label")
	if label != null:
		label.text = keys[score - 1] if score > 0 else ""
		label.visible = score > 0
		label.add_theme_color_override("font_color", colors[mini(maxi(score - 1, 0), 3)] if score > 0 else TEXT_DIM)


## Purple-outlined note with a shield glyph (recovery code tips and warnings).
static func tip_card(parent: Container, message_key: String) -> void:
	var card := PanelContainer.new()
	card.name = "Tip"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var face := StyleBoxFlat.new()
	face.bg_color = Color("#17142C", 0.9)
	face.border_color = Color(BORDER, 0.6)
	face.set_border_width_all(maxi(2, T.px(1)))
	face.set_corner_radius_all(T.px(16))
	face.set_content_margin_all(T.px(12))
	card.add_theme_stylebox_override("panel", face)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(10))
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = art("shield")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * T.px(22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = PURPLE_LIGHT
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var copy: Label = T.label(card, message_key, 13.5, TEXT_DIM)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(copy)


## Mint CTA with a dark glyph (play for Sign In, the caller's icon otherwise).
static func primary_button(parent: Container, key: String, icon: StringName, run: Callable) -> Button:
	var item: NeonButton = GameModesKit.primary_button(key, 54.0)
	item.name = "Primary_" + key
	var face := item.find_child("Glyph", true, false) as TextureRect
	if face != null and icon != &"play":
		face.texture = glyph(icon)
	item.pressed.connect(run)
	parent.add_child(item)
	return item


## Dark pill with a neon outline (purple by default, cyan for guest) and a tinted glyph.
static func outline_button(parent: Container, key: String, icon: StringName, run: Callable,
		tone: Color = Color.TRANSPARENT) -> Button:
	var accent: Color = tone if tone.a > 0.0 else (CYAN if icon == &"challenges" else BORDER)
	var params: Dictionary = {"radius": 16.0, "fill_a": Color("#181E36"), "fill_b": Color("#10152A"),
		"gradient_angle": 0.0, "border_a": accent, "border_b": accent.lightened(0.15), "border_width": 1.4,
		"glow_color": Color(accent, 0.32), "glow_size": 6.0, "top_highlight": 0.06, "inner_glow": 0.12}
	var item := NeonButton.new(key, params, 50.0)
	item.name = "Outline_" + key
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	GameModesKit._center_face(item, glyph(icon), TEXT, "secondary_button", 0.8, 22.0)
	var face := item.find_child("Glyph", true, false) as TextureRect
	if face != null:
		face.modulate = accent.lightened(0.25)
	item.pressed.connect(run)
	parent.add_child(item)
	return item


static func or_divider(parent: Container) -> void:
	var row := HBoxContainer.new()
	row.name = "Or"
	row.add_theme_constant_override("separation", T.px(12))
	parent.add_child(row)
	row.add_child(_line())
	var label: Label = T.label(parent, "OS28_OR", 13.0, TEXT_DIM)
	row.add_child(label)
	row.add_child(_line())


## Right-aligned cyan text link ("Forgot password?").
static func link(parent: Container, key: String, run: Callable) -> Button:
	var item := Button.new()
	item.name = "Link_" + key
	item.flat = true
	item.text = key
	item.focus_mode = Control.FOCUS_ALL
	item.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	item.custom_minimum_size.y = T.px(32)
	item.add_theme_font_size_override("font_size", T.px(14))
	item.add_theme_font_override("font", T.font(item, 0.6))
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		item.add_theme_color_override("font%s_color" % state, CYAN if state != "_hover" else MINT)
	item.pressed.connect(run)
	parent.add_child(item)
	return item


static func _line() -> Panel:
	var line := Panel.new()
	line.custom_minimum_size = Vector2(0, maxi(1, T.px(0.7)))
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_theme_stylebox_override("panel", _bar_face(Color("#2F3756")))
	return line


static func _icon_button(node_name: String, image: Texture2D, accessibility_key: String, tint: Color,
		edge: float) -> Button:
	var item := Button.new()
	item.name = node_name
	item.flat = true
	item.icon = image
	item.focus_mode = Control.FOCUS_ALL
	item.tooltip_text = accessibility_key
	item.accessibility_name = TranslationServer.translate(accessibility_key)
	item.custom_minimum_size = Vector2.ONE * T.px(44)
	item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_theme_constant_override("icon_max_width", T.px(edge))
	for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		item.add_theme_color_override("icon_%s_color" % state, tint)
	return item


static func _clear_line_edit_style(field: LineEdit) -> void:
	var empty := StyleBoxEmpty.new()
	for key: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(key, empty)

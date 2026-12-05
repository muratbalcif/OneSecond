class_name GameModesKit
extends RefCounted

## OS-39 shared builders for Game Modes, Mode Detail and Pause: neon background, circular back button,
## mint primary / slate secondary buttons, rule cards and entry animations. Sizes are logical (390 wide).

const T = preload("res://ui/design_system/arena_premium_theme.gd")


## Static neon backdrop (one SVG texture, no shader) placed right above SafeScreen's own background.
static func neon_background(screen: SafeScreen) -> TextureRect:
	var art := TextureRect.new()
	art.name = "NeonBackground"
	art.texture = T.gm_texture("arena_neon_background")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var base: Control = screen.get("_background")
	screen.move_child(art, base.get_index() + 1 if base != null else 0)
	return art


## 44 px circular back button with a light arrow.
static func back_button(run: Callable, key: String = "ACTION_BACK") -> Button:
	var button: Button = ProfileView.circle_button("BackButton", T.gm_texture("back_arrow"), key, run, 18,
		Color(T.GM_ELEVATED, 0.92), T.GM_BORDER)
	button.custom_minimum_size = Vector2.ONE * T.px(48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button


## Mint gradient CTA with dark text and a play glyph (Play, Resume).
static func primary_button(key: String, height: float = T.GM_PRIMARY_HEIGHT, glyph: String = "play_solid") -> NeonButton:
	var button := NeonButton.new(key, T.gm_mint_button(), height)
	button.name = "PrimaryButton"
	_center_face(button, T.gm_texture(glyph), T.GM_INK, "primary_button", 1.0, 20.0)
	return button


## Slate pill with light text (Restart, Main Menu).
static func secondary_button(key: String, glyph: StringName) -> NeonButton:
	var button := NeonButton.new(key, T.gm_secondary_button(), T.GM_SECONDARY_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center_face(button, ArcadeIcons.texture(glyph), T.GM_TEXT, "secondary_button", 0.7, 18.0)
	return button


## Icon and label centred together. The button keeps its key as (transparent) text for tests, focus and
## accessibility; a centred row draws the visible face because Godot pins button icons to one edge.
static func _center_face(button: NeonButton, glyph: Texture2D, ink: Color, role: String, weight: float,
		icon_edge: float) -> void:
	var center := CenterContainer.new()
	center.name = "Face"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	center.add_child(row)
	if glyph != null:
		var art: TextureRect = T.icon("", icon_edge, ink)
		art.name = "Glyph"
		art.texture = glyph
		row.add_child(art)
	var caption := Label.new()
	caption.name = "Caption"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_color_override("font_color", ink)
	row.add_child(caption)
	button.ready.connect(func() -> void:
		var face_font: Font = T.font(button, weight)
		caption.add_theme_font_override("font", face_font)
		caption.add_theme_font_size_override("font_size", T.gm_font(role))
		button.add_theme_font_override("font", face_font)
		button.add_theme_font_size_override("font_size", T.gm_font(role))
		button.set_ink(Color.TRANSPARENT)
		caption.text = button.text
		# Disabled CTAs dim as a whole.
		button.draw.connect(func() -> void: center.modulate.a = 0.45 if button.disabled else 1.0))


## One of the three rule tiles under the hero: tinted glyph over a short bold label.
static func rule_card(glyph: String, text: String, accent: Color, secondary: Color) -> GradientCard:
	var card := GradientCard.new(T.gm_card(accent, secondary, 0.14, 16.0), Vector4(8, 12, 8, 12))
	card.name = "RuleCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.0
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(column)
	var art: TextureRect = T.icon("", 28, accent)
	art.texture = T.gm_texture(glyph)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	var title := Label.new()
	title.text = text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", T.gm_font("rule"))
	title.add_theme_color_override("font_color", T.GM_TEXT)
	title.add_theme_font_override("font", T.font(column, 0.8))
	column.add_child(title)
	return card


static func text(host: Control, message: String, role: String, color: Color = T.GM_TEXT, weight: float = 0.0) -> Label:
	var item: Label = T.label(host, message, T.GM_TYPE[role], color, weight)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return item


## Entry: fade + short upward slide, staggered by `index` (180-220 ms). No motion with reduced motion.
static func enter(node: Control, index: int = 0) -> void:
	if T.reduced_motion():
		return
	node.modulate.a = 0.0
	var tween: Tween = node.create_tween()
	tween.tween_interval(0.035 * index)
	tween.tween_property(node, "modulate:a", 1.0, 0.2).set_ease(Tween.EASE_OUT)
	var offset: float = T.px(10)
	node.position.y += offset
	tween.parallel().tween_property(node, "position:y", node.position.y - offset, 0.2) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

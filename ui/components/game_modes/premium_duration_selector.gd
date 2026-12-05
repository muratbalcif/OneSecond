class_name PremiumDurationSelector
extends DurationSelector

## OS-39 Round Duration row: five equal 54 px options. Unselected slate, selected teal with cyan border,
## mint text, glow and check mark. Selection logic and signals stay in DurationSelector.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const SELECTED_FILL: Color = Color("#103B3C")


func _ready() -> void:
	super()
	add_theme_constant_override("separation", T.px(8))
	for option: Button in _buttons.values():
		style_option(option)


## Shared look so Extreme's single fixed "1s" chip matches the selector exactly.
static func style_option(option: Button) -> void:
	option.custom_minimum_size.y = T.px(54)
	option.add_theme_font_size_override("font_size", T.gm_font("duration"))
	option.add_theme_font_override("font", T.font(option, 0.9))
	option.add_theme_constant_override("icon_max_width", T.px(13))
	option.add_theme_constant_override("h_separation", T.px(3))
	for state: String in ["", "_hover", "_focus", "_disabled"]:
		option.add_theme_color_override("font%s_color" % state, T.GM_TEXT)
	for state: String in ["_pressed", "_hover_pressed"]:
		option.add_theme_color_override("font%s_color" % state, T.GM_MINT_LIGHT)
	for state: String in ["icon_normal", "icon_hover", "icon_pressed", "icon_hover_pressed", "icon_focus"]:
		option.add_theme_color_override("%s_color" % state, T.GM_MINT_LIGHT)
	for state: StringName in [&"normal", &"hover", &"disabled"]:
		option.add_theme_stylebox_override(state, _face(false, state == &"hover"))
	for state: StringName in [&"pressed", &"hover_pressed"]:
		option.add_theme_stylebox_override(state, _face(true, false))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = T.GM_MINT_LIGHT
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(T.px(16))
	focus.set_expand_margin_all(3)
	option.add_theme_stylebox_override(&"focus", focus)


static func _face(selected: bool, hover: bool) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = SELECTED_FILL if selected else (T.GM_ELEVATED if hover else T.GM_SURFACE)
	face.border_color = T.GM_CYAN if selected else T.GM_BORDER
	face.set_border_width_all(T.px(1.5) if selected else T.px(1))
	face.set_corner_radius_all(T.px(14))
	face.anti_aliasing = true
	face.content_margin_left = T.px(2)
	face.content_margin_right = T.px(2)
	if selected:
		face.shadow_color = Color(T.GM_CYAN, 0.35)
		face.shadow_size = T.px(5)
	return face


## Fixed duration (Extreme): one selected, non-interactive chip, not a selector.
static func fixed_chip(duration_ms: int) -> Button:
	var chip := Button.new()
	chip.name = "FixedDuration"
	chip.text = RoundDuration.label_key(duration_ms)
	chip.toggle_mode = true
	chip.button_pressed = true
	chip.focus_mode = Control.FOCUS_NONE
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.icon = ArcadeIcons.texture(&"check")
	chip.expand_icon = true
	chip.custom_minimum_size.x = T.px(96)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	style_option(chip)
	return chip

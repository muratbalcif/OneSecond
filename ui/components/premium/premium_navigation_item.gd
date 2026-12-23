class_name PremiumNavigationItem
extends Button

## One bottom-navigation destination. Active: cyan icon/label on an illuminated teal pill with a cyan underline.

var active: bool = false
var _pill: PremiumSurface
var _underline: Panel
var _icon: TextureRect
var _title: Label


func _init(key: String = "", icon_id: StringName = &"", is_active: bool = false) -> void:
	name = key
	active = is_active
	flat = true
	text = ""
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(ArenaPremiumTheme.px(ArenaPremiumTheme.TOUCH_MIN), ArenaPremiumTheme.px(ArenaPremiumTheme.TOUCH_MIN))
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = ArenaPremiumTheme.CYAN
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(ArenaPremiumTheme.px(16))
	add_theme_stylebox_override(&"focus", focus)
	_pill = PremiumSurface.new({"radius": 16.0, "border_width": 1.0, "fill_a": Color("#123B3F"),
		"fill_b": Color("#0E2A31"), "gradient_angle": 1.57, "border_a": Color(ArenaPremiumTheme.CYAN, 0.45),
		"border_b": Color(ArenaPremiumTheme.CYAN, 0.25), "glow_color": Color(ArenaPremiumTheme.CYAN, 0.28),
		"glow_size": 7.0, "spot_a": Color(ArenaPremiumTheme.CYAN, 0.22), "spot_a_geo": Vector3(0.5, 1.0, 0.7),
		"inner_glow": 0.3})
	_pill.show_behind_parent = true
	add_child(_pill)
	_pill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inset: int = ArenaPremiumTheme.px(2)
	_pill.offset_left = inset
	_pill.offset_right = -inset
	_underline = Panel.new()
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := StyleBoxFlat.new()
	line.bg_color = ArenaPremiumTheme.CYAN
	line.set_corner_radius_all(99)
	line.shadow_color = Color(ArenaPremiumTheme.CYAN, 0.8)
	line.shadow_size = ArenaPremiumTheme.px(4)
	_underline.add_theme_stylebox_override("panel", line)
	_pill.add_child(_underline)
	_underline.anchor_left = 0.3
	_underline.anchor_right = 0.7
	_underline.anchor_top = 1.0
	_underline.anchor_bottom = 1.0
	_underline.offset_top = -ArenaPremiumTheme.px(2.5)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", ArenaPremiumTheme.px(3))
	add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon = TextureRect.new()
	_icon.texture = ArcadeIcons.texture(icon_id)
	_icon.custom_minimum_size = Vector2.ONE * ArenaPremiumTheme.px(24)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_icon)
	_title = Label.new()
	_title.text = key
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(ArenaPremiumTheme.FONT_NAV))
	stack.add_child(_title)
	button_down.connect(func() -> void: _icon.scale = Vector2.ONE * 0.92)
	button_up.connect(func() -> void: _icon.scale = Vector2.ONE)
	_icon.resized.connect(func() -> void: _icon.pivot_offset = _icon.size * 0.5)
	_paint()


func _ready() -> void:
	_title.add_theme_font_override("font", ArenaPremiumTheme.font(self, 0.55 if active else 0.3))
	_title.resized.connect(_fit_title)
	_fit_title()
	tooltip_text = tr(_title.text)
	accessibility_name = tooltip_text
	if active and not ArenaPremiumTheme.reduced_motion():
		_pill.modulate.a = 0.0
		create_tween().tween_property(_pill, "modulate:a", 1.0, 0.2)


## Long names ("Competition") shrink a little instead of being cut on five-tab bars.
func _fit_title() -> void:
	# The active label also stays inside its pill.
	var room: float = _title.size.x - (ArenaPremiumTheme.px(8) if active else 0)
	var logical: float = ArenaPremiumTheme.FONT_NAV
	while room > 0.0 and logical > 8.5 and _title.get_theme_font("font").get_string_size(tr(_title.text),
			HORIZONTAL_ALIGNMENT_LEFT, -1, ArenaPremiumTheme.px(logical)).x > room:
		logical -= 0.25
	_title.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(logical))


func _paint() -> void:
	_pill.visible = active
	_icon.modulate = ArenaPremiumTheme.CYAN if active else Color("#A9A6D6")
	_title.add_theme_color_override("font_color", ArenaPremiumTheme.CYAN if active else Color("#E2E4F2"))

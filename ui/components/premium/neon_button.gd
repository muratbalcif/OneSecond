class_name NeonButton
extends Button

## Pill CTA with gradient fill, light border and inner top highlight.

var surface: PremiumSurface


func _init(key: String = "", params: Dictionary = {}, logical_height: float = 40.0) -> void:
	text = key
	custom_minimum_size.y = ArenaPremiumTheme.px(maxf(logical_height, 36.0))
	focus_mode = Control.FOCUS_ALL
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = ArenaPremiumTheme.px(16)
		empty.content_margin_right = ArenaPremiumTheme.px(14)
		add_theme_stylebox_override(state, empty)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = ArenaPremiumTheme.CYAN
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(ArenaPremiumTheme.px(ArenaPremiumTheme.RADIUS_BUTTON))
	add_theme_stylebox_override(&"focus", focus)
	add_theme_constant_override("h_separation", ArenaPremiumTheme.px(8))
	add_theme_constant_override("icon_max_width", ArenaPremiumTheme.px(15))
	var merged: Dictionary = {"radius": ArenaPremiumTheme.RADIUS_BUTTON, "border_width": 1.3,
		"top_highlight": 0.18, "inner_glow": 0.5}
	merged.merge(params, true)
	surface = PremiumSurface.new(merged)
	surface.show_behind_parent = true
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button_down.connect(func() -> void: surface.modulate = Color(1.18, 1.18, 1.25))
	button_up.connect(func() -> void: surface.modulate = Color.WHITE)


func _ready() -> void:
	add_theme_font_override("font", ArenaPremiumTheme.font(self, 0.9))
	add_theme_font_size_override("font_size", ArenaPremiumTheme.px(15))


func set_ink(color: Color) -> void:
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus", "_disabled"]:
		add_theme_color_override("font%s_color" % state, color)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_color_override("icon_%s_color" % state, color)

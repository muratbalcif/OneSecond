class_name GradientCard
extends PanelContainer

## Card shell: PremiumSurface behind, padded `content` slot, optional full-card hit target with press scale.

signal pressed

var surface: PremiumSurface
var content: MarginContainer
var hit: Button
var press_scale: float = 0.97
var press_seconds: float = 0.12
var _press_tween: Tween


func _init(params: Dictionary = {}, padding: Vector4 = Vector4.ONE * ArenaPremiumTheme.CARD_PAD) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	surface = PremiumSurface.new(params)
	add_child(surface)
	content = MarginContainer.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("margin_left", ArenaPremiumTheme.px(padding.x))
	content.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(padding.y))
	content.add_theme_constant_override("margin_right", ArenaPremiumTheme.px(padding.z))
	content.add_theme_constant_override("margin_bottom", ArenaPremiumTheme.px(padding.w))
	add_child(content)
	resized.connect(func() -> void: pivot_offset = size * 0.5)


## Whole card becomes one button; `key` stays as its (transparent) text for accessibility and tests.
func make_pressable(key: String, radius: float = ArenaPremiumTheme.RADIUS_CARD) -> Button:
	hit = Button.new()
	hit.name = "Hit"
	hit.text = key
	hit.flat = true
	hit.focus_mode = Control.FOCUS_ALL
	hit.tooltip_text = key
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus", "_disabled"]:
		hit.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = ArenaPremiumTheme.CYAN
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(ArenaPremiumTheme.px(radius))
	hit.add_theme_stylebox_override(&"focus", focus)
	hit.button_down.connect(_set_pressed_look.bind(true))
	hit.button_up.connect(_set_pressed_look.bind(false))
	hit.pressed.connect(func() -> void: pressed.emit())
	add_child(hit)
	return hit


func _set_pressed_look(down: bool) -> void:
	surface.modulate = Color(1.12, 1.12, 1.18) if down else Color.WHITE
	if _press_tween != null:
		_press_tween.kill()
	var target := Vector2.ONE * (press_scale if down else 1.0)
	if ArenaPremiumTheme.reduced_motion():
		scale = Vector2.ONE
		return
	_press_tween = create_tween()
	_press_tween.tween_property(self, "scale", target, press_seconds if down else 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

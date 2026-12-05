class_name PremiumProgressBar
extends ProgressBar

## Rounded neon meter: dark track, two-colour gradient fill, soft glow. Animates upward changes.

var color_a: Color = ArenaPremiumTheme.CYAN
var color_b: Color = ArenaPremiumTheme.MINT
var track: Color = Color("#1B2347")
var glow: bool = true
var _tween: Tween


func _init(logical_height: float = 6.0) -> void:
	show_percentage = false
	custom_minimum_size.y = ArenaPremiumTheme.px(logical_height)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for slot: StringName in [&"background", &"fill"]:
		add_theme_stylebox_override(slot, StyleBoxEmpty.new())


func configure(earned: int, required: int, animate: bool = false) -> PremiumProgressBar:
	max_value = maxi(1, required)
	var target: float = clampf(float(earned), 0.0, max_value)
	if _tween != null:
		_tween.kill()
	if animate and target > value and not ArenaPremiumTheme.reduced_motion():
		_tween = create_tween()
		_tween.tween_property(self, "value", target, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		value = target
	return self


func colors(a: Color, b: Color) -> PremiumProgressBar:
	color_a = a
	color_b = b
	queue_redraw()
	return self


func _draw() -> void:
	var h: float = size.y
	if size.x <= h:
		return
	var r: float = h * 0.5
	var back := StyleBoxFlat.new()
	back.bg_color = track
	back.set_corner_radius_all(ceili(r))
	draw_style_box(back, Rect2(Vector2.ZERO, size))
	var ratio: float = clampf(float(value / max_value), 0.0, 1.0) if max_value > 0.0 else 0.0
	if ratio <= 0.0:
		return
	var w: float = maxf(h, size.x * ratio)
	if glow:
		var halo := StyleBoxFlat.new()
		halo.bg_color = Color(color_b, 0.0)
		halo.shadow_color = Color(color_b, 0.45)
		halo.shadow_size = ceili(h * 0.9)
		halo.set_corner_radius_all(ceili(r))
		draw_style_box(halo, Rect2(0, 0, w, h))
	var end_color: Color = color_a.lerp(color_b, ratio)
	draw_circle(Vector2(r, r), r, color_a, true, -1.0, true)
	draw_circle(Vector2(w - r, r), r, end_color, true, -1.0, true)
	if w - h > 0.0:
		draw_polygon(PackedVector2Array([Vector2(r, 0), Vector2(w - r, 0), Vector2(w - r, h), Vector2(r, h)]),
			PackedColorArray([color_a, end_color, end_color, color_a]))
	draw_line(Vector2(r, h * 0.28), Vector2(w - r, h * 0.28), Color(1, 1, 1, 0.25), maxf(1.0, h * 0.18), true)

class_name ArenaSurface
extends Control

## Frameless play area. Only high contrast keeps an outline; round outcomes flash a coloured edge glow.

const FLASH_SECONDS: float = 0.35

var high_contrast: bool = false
var _flash_color: Color = Color.TRANSPARENT
var _flash_strength: float = 0.0:
	set(value):
		_flash_strength = value
		queue_redraw()
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func flash(color: Color, reduced_motion: bool) -> void:
	if _tween != null:
		_tween.kill()
	_flash_color = color
	_flash_strength = 1.0
	_tween = create_tween()
	if reduced_motion:
		# No fade: a steady tint for the same moment, then off.
		_tween.tween_interval(FLASH_SECONDS)
		_tween.tween_property(self, "_flash_strength", 0.0, 0.0)
	else:
		_tween.tween_property(self, "_flash_strength", 0.0, FLASH_SECONDS).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	if size.x < 32.0 or size.y < 32.0:
		return
	var frame := Rect2(Vector2.ONE, size - Vector2.ONE * 2.0)
	if high_contrast:
		draw_rect(frame, DesignTokens.TEXT_PRIMARY, false, 4.0)
	if _flash_strength <= 0.0:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = Color(_flash_color, 0.05 * _flash_strength)
	box.border_color = Color(_flash_color, 0.85 * _flash_strength)
	box.set_border_width_all(6)
	box.set_corner_radius_all(ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_RADIUS))
	box.anti_aliasing = true
	draw_style_box(box, frame)
	# Glow fades inward from the edge only, so the answers stay readable.
	box.draw_center = false
	box.border_blend = true
	box.border_color = Color(_flash_color, 0.4 * _flash_strength)
	box.set_border_width_all(ArenaPremiumTheme.px(16))
	draw_style_box(box, frame)

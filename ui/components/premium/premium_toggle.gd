class_name PremiumToggle
extends Control

## Mobile-style switch: green track with the thumb right when on, slate track with a muted thumb left when off.
## Visual only: the owning settings row receives the tap so one tap changes the value exactly once.

const DURATION: float = 0.15

var on: bool = false
## Track colour when on; the pause modal uses mint instead of the settings green.
var on_color: Color = ArenaPremiumTheme.TOGGLE_ON
var _t: float = 0.0
var _tween: Tween


func _init(initial: bool = false) -> void:
	name = "Toggle"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(ArenaPremiumTheme.px(46), ArenaPremiumTheme.px(26))
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	on = initial
	_t = 1.0 if initial else 0.0


func set_on(value: bool, animate: bool = true) -> void:
	if value == on and (_tween == null or not _tween.is_running()):
		return
	on = value
	if _tween != null:
		_tween.kill()
	var target: float = 1.0 if on else 0.0
	if not animate or ArenaPremiumTheme.reduced_motion() or not is_inside_tree():
		_t = target
		queue_redraw()
		return
	_tween = create_tween()
	_tween.tween_method(_set_progress, _t, target, DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_animating() -> bool:
	return _tween != null and _tween.is_running()


func progress() -> float:
	return _t


func _set_progress(value: float) -> void:
	_t = value
	queue_redraw()


func _draw() -> void:
	var track := Rect2(Vector2.ZERO, size)
	var radius: float = size.y * 0.5
	var fill: Color = ArenaPremiumTheme.TOGGLE_OFF.lerp(on_color, _t)
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(int(radius))
	style.anti_aliasing = true
	if _t > 0.01:
		style.shadow_color = Color(on_color, 0.35 * _t)
		style.shadow_size = ArenaPremiumTheme.px(4)
	draw_style_box(style, track)
	# Inner highlight along the top of the track.
	var shine := StyleBoxFlat.new()
	shine.bg_color = Color(1, 1, 1, 0.10 + 0.08 * _t)
	shine.set_corner_radius_all(int(radius * 0.8))
	shine.anti_aliasing = true
	draw_style_box(shine, Rect2(Vector2(radius * 0.5, size.y * 0.1), Vector2(size.x - radius, size.y * 0.28)))
	var inset: float = ArenaPremiumTheme.px(2.5)
	var thumb_radius: float = radius - inset
	var x: float = lerpf(inset + thumb_radius, size.x - inset - thumb_radius, _t)
	var center := Vector2(x, size.y * 0.5)
	draw_circle(center + Vector2(0, ArenaPremiumTheme.px(1)), thumb_radius, Color(0, 0, 0, 0.25))
	draw_circle(center, thumb_radius, Color("#D9DDEA").lerp(Color.WHITE, _t))

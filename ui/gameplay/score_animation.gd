class_name ScoreAnimation
extends Control

var _counter: Label
var _points: Label
var _tween: Tween
var _last_award: int = -1


func attach(layer: Control, counter: Label) -> void:
	_counter = counter
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 8
	layer.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_points = Label.new()
	_points.mouse_filter = MOUSE_FILTER_IGNORE
	_points.add_theme_color_override("font_color", CircularTimer.GREEN)
	_points.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(22))
	_points.hide()
	add_child(_points)


func award(round_id: int, amount: int, origin: Vector2, animate: bool) -> bool:
	if round_id <= _last_award or amount <= 0:
		return false
	_last_award = round_id
	cancel()
	if animate and is_inside_tree():
		_points.text = "+%d" % amount
		_points.reset_size()
		var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
		_points.position = inverse * origin - _points.size * 0.5
		_points.modulate.a = 1.0
		_points.show()
		var target: Vector2 = inverse * (_counter.get_global_transform_with_canvas() * (_counter.size * 0.5))
		_tween = create_tween().set_parallel(true)
		_tween.tween_property(_points, "position", target - _points.size * 0.5, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_points, "modulate:a", 0.0, 0.12).set_delay(0.16)
		_tween.finished.connect(_points.hide)
	return true


## Short scale bump for a HUD number that just went up.
static func pop(item: Control, peak: float) -> void:
	if not item.is_inside_tree() or SettingsService.reduced_motion or SaveService.store.effect_intensity == 0:
		return
	item.pivot_offset = item.size * 0.5
	var tween: Tween = item.create_tween()
	tween.tween_property(item, "scale", Vector2.ONE * peak, 0.08).set_ease(Tween.EASE_OUT)
	tween.tween_property(item, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func cancel() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	if _points != null:
		_points.hide()

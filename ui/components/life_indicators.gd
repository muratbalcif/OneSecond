class_name LifeIndicators
extends Control

const PINK := Color("#FF4C91")
const FRONT := Color("#FF90B7")
const OUTLINE := Color("#ED4A8F")

var _remaining: int = 3
var _heart: PackedVector2Array


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(ArenaPremiumTheme.px(74), ArenaPremiumTheme.px(36))
	var curve := Curve2D.new()
	curve.add_point(Vector2(0, -0.46), Vector2(0.28, -0.66), Vector2(-0.28, -0.66))
	curve.add_point(Vector2(-0.97, -0.26), Vector2(0, -0.58), Vector2(0, 0.46))
	curve.add_point(Vector2(0, 0.84), Vector2(-0.42, -0.33), Vector2(0.42, -0.33))
	curve.add_point(Vector2(0.97, -0.26), Vector2(0, 0.46), Vector2(0, -0.58))
	curve.add_point(Vector2(0, -0.46), Vector2(0.28, -0.66))
	_heart = curve.tessellate(4)


func display(lives: int) -> void:
	if lives != _remaining:
		_remaining = lives
		queue_redraw()


func _draw() -> void:
	var gap: float = ArenaPremiumTheme.px(24)
	var radius: float = ArenaPremiumTheme.px(9)
	for index: int in range(3):
		var center := Vector2(size.x * 0.5 + (index - 1) * gap, size.y * 0.5)
		var shape: PackedVector2Array = Transform2D(0.0, Vector2.ONE * radius, 0.0, center) * _heart
		if index < _remaining:
			draw_colored_polygon(shape, PINK)
			draw_polyline(shape, FRONT, 2.0, true)
		else:
			draw_polyline(shape, OUTLINE, 2.0, true)

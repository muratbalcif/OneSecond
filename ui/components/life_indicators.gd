class_name LifeIndicators
extends Control

var _remaining: int = 3

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(170.0, 42.0)


func display(lives: int) -> void:
	if lives != _remaining:
		_remaining = lives
		queue_redraw()


func _draw() -> void:
	for index: int in range(3):
		var center := Vector2((size.x - 126.0) * 0.5 + index * 63.0, size.y * 0.5)
		var shape := PackedVector2Array([
			center + Vector2(-20, -10), center + Vector2(-11,-19), center + Vector2(0,-13),
			center + Vector2(11,-19), center + Vector2(20,-10), center + Vector2(18,2), center + Vector2(0,19),
			center + Vector2(-18,2),
		])
		if index < _remaining:
			draw_colored_polygon(shape, DesignTokens.ERROR)
		shape.append(shape[0])
		draw_polyline(shape, DesignTokens.ERROR if index < _remaining else DesignTokens.TEXT_SECONDARY, 2.0, true)

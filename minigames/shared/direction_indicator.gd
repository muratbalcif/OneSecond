class_name DirectionIndicator
extends RefCounted

const ARROW: Array[Vector2] = [
	Vector2(-0.48, -0.13), Vector2(0.0, -0.13), Vector2(0.0, -0.36),
	Vector2(0.48, 0.0), Vector2(0.0, 0.36), Vector2(0.0, 0.13), Vector2(-0.48, 0.13),
]


static func draw_arrow(canvas: CanvasItem, center: Vector2, direction: Vector2i, span: float, color: Color) -> void:
	var points := PackedVector2Array()
	var forward := Vector2(direction)
	var across := Vector2(-forward.y, forward.x)
	for point: Vector2 in ARROW:
		points.append(center + (forward * point.x + across * point.y) * span)
	canvas.draw_colored_polygon(points, color)

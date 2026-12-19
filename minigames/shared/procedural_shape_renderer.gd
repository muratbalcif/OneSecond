class_name ProceduralShapeRenderer
extends RefCounted

const SYMBOLS: Array[String] = ["●", "■", "▲", "◆"]
## draw_mark accepts 0..MARKS-1. Games that name a shape in text use the first four only.
const MARKS: int = 10


static func draw_mark(canvas: CanvasItem, index: int, center: Vector2, radius: float, color: Color) -> void:
	match index:
		0:
			canvas.draw_circle(center, radius, color, true, -1.0, true)
		1:
			var offset := Vector2.ONE * radius * 0.79
			canvas.draw_rect(Rect2(center - offset, offset * 2.0), color)
		2:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius, radius * 0.77),
				center + Vector2(-radius, radius * 0.77),
			]), color)
		3:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
				center + Vector2.DOWN * radius, center + Vector2.LEFT * radius,
			]), color)
		4:
			canvas.draw_colored_polygon(_star(center, radius, 5, 0.45), color)
		5:
			var arm: float = radius * 0.34
			canvas.draw_rect(Rect2(center - Vector2(radius, arm), Vector2(radius, arm) * 2.0), color)
			canvas.draw_rect(Rect2(center - Vector2(arm, radius), Vector2(arm, radius) * 2.0), color)
		6:
			canvas.draw_arc(center, radius * 0.74, 0.0, TAU, 40, color, radius * 0.4, true)
		7:
			canvas.draw_colored_polygon(_star(center, radius, 3, 0.87), color)
		8:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-radius, -radius * 0.2), center + Vector2(0.0, -radius), center + Vector2(radius, -radius * 0.2),
				center + Vector2(radius, radius * 0.6), center + Vector2(0.0, -radius * 0.2), center + Vector2(-radius, radius * 0.6),
			]), color)
		9:
			canvas.draw_rect(Rect2(center + Vector2(-radius, -radius * 0.72), Vector2(radius * 2.0, radius * 0.48)), color)
			canvas.draw_rect(Rect2(center + Vector2(-radius, radius * 0.24), Vector2(radius * 2.0, radius * 0.48)), color)


static func _star(center: Vector2, radius: float, spikes: int, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in spikes * 2:
		points.append(center + Vector2.from_angle(-PI * 0.5 + PI * index / spikes) * radius * (1.0 if index % 2 == 0 else inner))
	return points

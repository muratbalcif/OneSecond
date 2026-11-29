class_name ProceduralShapeRenderer
extends RefCounted

const SYMBOLS: Array[String] = ["●", "■", "▲", "◆"]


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

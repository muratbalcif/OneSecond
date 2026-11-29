class_name ArenaSurface
extends Control

var high_contrast: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x < 32.0 or size.y < 32.0:
		return
	var frame := Rect2(Vector2.ONE, size - Vector2.ONE * 2.0)
	draw_rect(frame, DesignTokens.BACKGROUND.lerp(DesignTokens.SURFACE, 0.30))
	draw_rect(frame, DesignTokens.TEXT_PRIMARY if high_contrast else DesignTokens.BORDER,
		false, 4.0 if high_contrast else 2.0)
	var marker: Color = DesignTokens.ACCENT.lerp(DesignTokens.SURFACE, 0.35)
	for side: Vector2 in [Vector2.ONE, Vector2(-1, 1), Vector2(1, -1), -Vector2.ONE]:
		var corner: Vector2 = size * 0.5 + side * (size * 0.5 - Vector2.ONE * 16.0)
		draw_line(corner, corner - Vector2(side.x * 30, 0), marker, 3.0)
		draw_line(corner, corner - Vector2(0, side.y * 30), marker, 3.0)

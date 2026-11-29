class_name ModeGlyph
extends Control

var mode: StringName


func _ready() -> void:
	custom_minimum_size = Vector2(124, 124)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var ink: Color = ModePresentation.color_for(mode)
	draw_circle(center, 49.0, Color(ink, 0.13), true, -1.0, true)
	match mode:
		&"classic":
			draw_arc(center, 26, -PI / 2, PI * 1.3, 24, ink, 5, true)
			draw_line(center, center + Vector2(11, -14), ink, 5, true)
			draw_line(center + Vector2(-9, -34), center + Vector2(9, -34), ink, 4, true)
		&"survival":
			var heart := PackedVector2Array([Vector2(-29, -10), Vector2(-22, -24), Vector2(-10, -27),
				Vector2(0, -17), Vector2(10, -27), Vector2(22, -24), Vector2(29, -10),
				Vector2(25, 4), Vector2(0, 27), Vector2(-25, 4)])
			draw_set_transform(center)
			draw_colored_polygon(heart, ink)
		&"marathon":
			for lane: int in range(3):
				var radius: float = 17.0 + lane * 8.0
				draw_arc(center, radius, -0.1, PI * 1.66, 25, ink, 3.0, true)
			draw_line(center + Vector2(8, -19), center + Vector2(17, -35), ink, 4.0, true)
		&"zen":
			draw_arc(center, 27.0, 0.2, TAU - 0.48, 24, ink, 3.0, true)
			draw_circle(center, 5.0, ink, true, -1.0, true)
		&"extreme":
			draw_set_transform(center)
			draw_colored_polygon(PackedVector2Array([Vector2(8, -34), Vector2(-25, 6),
				Vector2(-3, 6), Vector2(-12, 34), Vector2(25, -8), Vector2(4, -8)]), ink)
		&"category_master":
			draw_set_transform(center)
			for item: Vector2 in [Vector2(-16, -16), Vector2(16, -16), Vector2(-16, 16), Vector2(16, 16)]:
				var filled: bool = item.x == item.y
				draw_rect(Rect2(item - Vector2(10, 10), Vector2(20, 20)), ink, filled, -1.0 if filled else 3.0)

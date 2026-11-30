class_name ProfileAvatar
extends Control

var avatar_id: String = "avatar_default"


func _ready() -> void:
	custom_minimum_size = Vector2(112, 112)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.5)
	var tone: Color = DesignTokens.PRIMARY
	match avatar_id:
		"avatar_neon": tone = DesignTokens.ACCENT
		"avatar_sunrise": tone = DesignTokens.REWARD
	draw_circle(center, 53.0, DesignTokens.SURFACE_ELEVATED)
	draw_arc(center, 43.0, 0.0, TAU, 40, tone, 3.0, true)
	match avatar_id:
		"avatar_neon":
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-12, -29), center + Vector2(13, -29),
				center + Vector2(2, -4), center + Vector2(24, -4),
				center + Vector2(-9, 29), center + Vector2(-1, 4),
				center + Vector2(-20, 4),
			]), tone)
		"avatar_sunrise":
			draw_arc(center + Vector2(0, 8), 18.0, PI, TAU, 20, tone, 5.0, true)
			draw_line(center + Vector2(-28, 11), center + Vector2(28, 11), tone, 4.0, true)
		_:
			draw_circle(center + Vector2(0, -12), 12.0, tone)
			draw_arc(center + Vector2(0, 22), 20.0, PI, TAU, 20, tone, 6.0, true)

class_name ProfileAvatar
extends Control

var avatar_id: String = "avatar_default"


func _ready() -> void:
	custom_minimum_size = Vector2(112, 112)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var center := size * 0.5
	var radius: float = mini(size.x, size.y) * 0.475
	var tone: Color = DesignTokens.PRIMARY
	match avatar_id:
		"avatar_neon": tone = DesignTokens.ACCENT
		"avatar_sunrise": tone = DesignTokens.REWARD
	draw_circle(center, radius, DesignTokens.SURFACE_ELEVATED)
	draw_arc(center, radius * 0.81, 0.0, TAU, 40, tone, maxf(2.0, radius * 0.06), true)
	match avatar_id:
		"avatar_neon":
			var s: float = radius / 53.0
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-12, -29) * s, center + Vector2(13, -29) * s,
				center + Vector2(2, -4) * s, center + Vector2(24, -4) * s,
				center + Vector2(-9, 29) * s, center + Vector2(-1, 4) * s,
				center + Vector2(-20, 4) * s,
			]), tone)
		"avatar_sunrise":
			var s: float = radius / 53.0
			draw_arc(center + Vector2(0, 8) * s, 18.0 * s, PI, TAU, 20, tone, maxf(3.0, 5.0 * s), true)
			draw_line(center + Vector2(-28, 11) * s, center + Vector2(28, 11) * s, tone, maxf(2.0, 4.0 * s), true)
		_:
			var s: float = radius / 53.0
			draw_circle(center + Vector2(0, -12) * s, 12.0 * s, tone)
			draw_arc(center + Vector2(0, 22) * s, 20.0 * s, PI, TAU, 20, tone, maxf(3.0, 6.0 * s), true)

class_name ArcadeSliderTrack
extends Control

var value: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_value(next_value: float) -> void:
	value = clampf(next_value, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if size.x <= 48.0:
		return
	var left: float = 24.0
	var right: float = size.x - 24.0
	var center_y: float = size.y * 0.5
	var track := Rect2(Vector2(left, center_y - 5.0), Vector2(right - left, 10.0))
	draw_rect(track, DesignTokens.SURFACE_ELEVATED, true)
	draw_circle(Vector2(left, center_y), 5.0, DesignTokens.SURFACE_ELEVATED)
	draw_circle(Vector2(right, center_y), 5.0, DesignTokens.SURFACE_ELEVATED)
	if value > 0.0:
		draw_rect(Rect2(track.position, Vector2(track.size.x * value, track.size.y)),
			DesignTokens.PRIMARY, true)
		draw_circle(Vector2(left + track.size.x * value, center_y), 5.0, DesignTokens.PRIMARY)

class_name RewardChest
extends Control

var openness: float = 0.0:
	set(value):
		openness = clampf(value, 0.0, 1.0)
		queue_redraw()


func _ready() -> void:
	custom_minimum_size = Vector2(112, 106)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reveal(reduced_motion: bool) -> void:
	if reduced_motion:
		openness = 1.0
	else:
		openness = 0.0
		create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
			.tween_property(self, "openness", 1.0, 0.36)


func _draw() -> void:
	var origin := Vector2(size.x * 0.5, size.y * 0.5)
	var base := Rect2(origin + Vector2(-38, 3), Vector2(76, 34))
	var lid := Rect2(origin + Vector2(-40, -15 - 20.0 * openness), Vector2(80, 18))
	draw_rect(base, DesignTokens.SURFACE_ELEVATED)
	draw_rect(lid, DesignTokens.SURFACE_ELEVATED)
	draw_rect(base, DesignTokens.REWARD, false, 3.0)
	draw_rect(lid, DesignTokens.REWARD, false, 3.0)
	var gem_center: Vector2 = origin + Vector2(0, 9 - 20.0 * openness)
	var gem := PackedVector2Array([gem_center + Vector2(0, -9), gem_center + Vector2(8, 0),
		gem_center + Vector2(0, 9), gem_center + Vector2(-8, 0)])
	draw_colored_polygon(gem, DesignTokens.REWARD)

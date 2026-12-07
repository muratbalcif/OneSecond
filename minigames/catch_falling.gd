class_name CatchFalling
extends PerfectTiming

const BALL: Color = Color("#FFD166")


func prompt_key() -> String:
	return "CATCH_FALLING"


func lane_rect() -> Rect2:
	return Rect2(Vector2(size.x * 0.35, size.y * 0.28), Vector2(size.x * 0.3, size.y * 0.66))


func _draw() -> void:
	var lane: Rect2 = lane_rect()
	if not lane.has_area() or zone == Vector2.ZERO:
		return
	draw_rect(play_area(), SURFACE)
	draw_rect(lane, Color("#141521"))
	var band := Rect2(Vector2(lane.position.x, lane.position.y + lane.size.y * zone.x),
		Vector2(lane.size.x, lane.size.y * (zone.y - zone.x)))
	draw_rect(band, PRIMARY)
	draw_rect(band, INK, false, 4.0)
	var radius: float = lane.size.x * 0.22
	var center := Vector2(lane.get_center().x, lane.position.y + lane.size.y * _progress)
	draw_circle(center, radius, BALL, true, -1.0, true)
	draw_circle(center, radius, INK, false, 3.0, true)

class_name StopTheBar
extends PerfectTiming

## The marker bounces once, so the zone is crossed twice at double speed and is widened to stay reachable.


func prepare() -> bool:
	if not super():
		return false
	var center: float = (zone.x + zone.y) * 0.5
	var half: float = minf((zone.y - zone.x) * 0.75, 0.2)
	zone = Vector2(maxf(center - half, 0.05), minf(center + half, 0.95))
	return true


func prompt_key() -> String:
	return "STOP_THE_BAR"


func is_challenge_valid() -> bool:
	return zone.x > 0.0 and zone.y < 1.0 and (zone.y - zone.x) * context.duration_ms * 0.5 >= 150.0


func progress_at(elapsed_usec: int) -> float:
	var linear: float = super(elapsed_usec) * 2.0
	return linear if linear <= 1.0 else 2.0 - linear

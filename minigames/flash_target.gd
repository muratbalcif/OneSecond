class_name FlashTarget
extends BaseMiniGame

const FADE_USEC: int = 85000
const SURFACE: Color = Color("#202231")
const PRIMARY: Color = Color("#79E8B0")

var appearance_usec: int
var target_fraction: Vector2
var elapsed_usec: int


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	var duration_usec: int = mini(context.duration_ms, 1000) * 1000
	appearance_usec = roundi(duration_usec * rng.randf_range(0.10, 0.30))
	target_fraction = Vector2(rng.randf_range(0.24, 0.76), rng.randf_range(0.22, 0.78))
	ChallengePrompt.mount(self, "WAIT_THEN_TAP")
	resized.connect(queue_redraw)
	return true


func reaction_cue_usec() -> int:
	return appearance_usec


func is_challenge_valid() -> bool:
	return appearance_usec > 0 and appearance_usec + FADE_USEC + 500000 <= context.duration_ms * 1000


func play_area() -> Rect2:
	return Rect2(size * Vector2(0.04, 0.27), size * Vector2(0.92, 0.69))


func target_center() -> Vector2:
	var area: Rect2 = play_area()
	return area.position + target_fraction * area.size


func target_radius() -> float:
	var area: Rect2 = play_area()
	return minf(area.size.x, area.size.y) * 0.125


func advance_active(active_usec: int) -> void:
	if not _active or _suspended:
		return
	var previous: int = elapsed_usec
	elapsed_usec = active_usec
	if elapsed_usec >= appearance_usec and previous < appearance_usec + FADE_USEC:
		queue_redraw()


func _draw() -> void:
	var area: Rect2 = play_area()
	if not area.has_area():
		return
	draw_rect(area, SURFACE)
	if elapsed_usec < appearance_usec:
		return
	var progress: float = clampf(float(elapsed_usec - appearance_usec) / FADE_USEC, 0.0, 1.0)
	var opacity: float = lerpf(0.24, 1.0, smoothstep(0.0, 1.0, progress))
	var center: Vector2 = target_center()
	var radius: float = target_radius()
	draw_circle(center, radius, Color(PRIMARY, opacity), true, -1.0, true)
	draw_circle(center, radius * 0.58, Color(SURFACE, opacity), false, 5.0, true)
	draw_circle(center, radius * 0.15, Color(SURFACE, opacity), true, -1.0, true)


func submit_input(input: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, input)
	if not play_area().has_point(point):
		return
	if elapsed_usec < appearance_usec:
		fail(&"ROUND_EARLY_TAP")
	elif point.distance_squared_to(target_center()) <= target_radius() * target_radius():
		finish()
	else:
		fail(&"ROUND_MISSED_TARGET")

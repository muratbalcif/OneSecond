class_name GravitySwitch
extends BaseMiniGame

const RETURN_SPEED: float = 2.25
const SURFACE: Color = Color("#202231")
const PRIMARY: Color = Color("#79E8B0")
const DANGER: Color = Color("#FF647C")

# Course coordinates run from -1 at the left endpoint to +1 at the right.
var safe_side: int
var initial_side: int
var travel_usec: int
var elapsed_usec: int
var reversed_at_usec: int = -1
var ball_position: float


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	safe_side = -1 if rng.randi_range(0, 1) == 0 else 1
	initial_side = -1 if rng.randi_range(0, 1) == 0 else 1
	var duration_usec: int = mini(context.duration_ms, 1800) * 1000
	travel_usec = roundi(duration_usec * rng.randf_range(0.43, 0.50))
	ChallengePrompt.mount(self, "GUIDE_BALL")
	var hint: ChallengePrompt = ChallengePrompt.mount(self, "GRAVITY_REVERSE_HINT")
	hint.anchor_top = 0.22
	hint.anchor_bottom = 0.38
	hint.add_theme_font_size_override("font_size", 50)
	resized.connect(queue_redraw)
	return true


func reaction_cue_usec() -> int:
	return -1 if initial_side == safe_side else 0


func is_challenge_valid() -> bool:
	return travel_usec > 0 and travel_usec + ceili(2.0 * travel_usec / RETURN_SPEED) < context.duration_ms * 1000


func direction() -> int:
	return initial_side if reversed_at_usec < 0 else -initial_side


func position_at(active_usec: int) -> float:
	if reversed_at_usec < 0:
		return initial_side * float(active_usec) / travel_usec
	var outward: float = float(reversed_at_usec) / travel_usec
	var returned: float = float(active_usec - reversed_at_usec) / travel_usec * RETURN_SPEED
	return initial_side * (outward - returned)


func arrival_usec() -> int:
	if reversed_at_usec < 0:
		return travel_usec
	return reversed_at_usec + ceili((travel_usec + reversed_at_usec) / RETURN_SPEED)


func advance_active(active_usec: int) -> void:
	if not _active or _suspended or active_usec == elapsed_usec:
		return
	elapsed_usec = active_usec
	ball_position = clampf(position_at(elapsed_usec), -1.0, 1.0)
	queue_redraw()
	if elapsed_usec >= arrival_usec():
		if direction() == safe_side:
			finish()
		else:
			fail(&"ROUND_COLLISION")


func play_area() -> Rect2:
	return Rect2(size * Vector2(0.04, 0.40), size * Vector2(0.92, 0.55))


func _draw() -> void:
	var area: Rect2 = play_area()
	if area.size.x < 48.0 or area.size.y < 48.0:
		return
	draw_rect(area, SURFACE)
	var radius: float = minf(area.size.x, area.size.y) * 0.083
	var center: Vector2 = area.get_center()
	var distance: float = area.size.x * 0.36
	var goal := Vector2(center.x + safe_side * distance, center.y)
	var obstacle := Vector2(center.x - safe_side * distance, center.y)
	draw_line(goal, obstacle, Color("#79A9FF"), 4.0, true)
	draw_circle(goal, radius * 1.37, PRIMARY, false, 6.0, true)
	draw_arc(goal, radius * 1.72, 0.0, TAU, 40, PRIMARY, 3.0, true)
	var corner := Vector2.ONE * radius * 1.15
	draw_rect(Rect2(obstacle - corner, corner * 2.0), DANGER)
	var tip: Vector2 = Vector2.ONE * radius * 0.67
	draw_line(obstacle - tip, obstacle + tip, SURFACE, 6.0, true)
	draw_line(obstacle + Vector2(-tip.x, tip.y), obstacle + Vector2(tip.x, -tip.y), SURFACE, 6.0, true)
	var ball := Vector2(center.x + ball_position * distance, center.y)
	draw_circle(ball, radius, Color.WHITE, true, -1.0, true)
	var pointer := Vector2(ball.x, ball.y - radius * 2.4)
	var head := Vector2(pointer.x + direction() * radius * 0.7, pointer.y)
	draw_line(Vector2(pointer.x - direction() * radius * 0.65, pointer.y), head, Color.WHITE, 6.0, true)
	draw_line(head, head + Vector2(-direction() * radius * 0.44, -radius * 0.36), Color.WHITE, 6.0, true)
	draw_line(head, head + Vector2(-direction() * radius * 0.44, radius * 0.36), Color.WHITE, 6.0, true)


func submit_input(input: InputEvent) -> void:
	if reversed_at_usec >= 0 or not play_area().has_point(TouchTarget.press(self, input)):
		return
	reversed_at_usec = elapsed_usec
	note_reaction(elapsed_usec)
	queue_redraw()

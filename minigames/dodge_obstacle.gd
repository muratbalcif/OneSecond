class_name DodgeObstacle
extends BaseMiniGame

const LANE_COUNT: int = 3
const SURFACE: Color = Color("#202231")
const PRIMARY: Color = Color("#79E8B0")
const DANGER: Color = Color("#FF647C")

var starting_lane: int
var player_lane: int
var blocked_neighbor: int = -1
var collision_usec: int
var elapsed_usec: int
var _swipe := SwipeRecognizer.new()


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	starting_lane = rng.randi_range(0, LANE_COUNT - 1)
	player_lane = starting_lane
	if starting_lane == 1:
		blocked_neighbor = 0 if rng.randi_range(0, 1) == 0 else 2
	var duration_usec: int = mini(context.duration_ms, 2000) * 1000
	collision_usec = roundi(duration_usec * rng.randf_range(0.82, 0.92))
	ChallengePrompt.mount(self, "DODGE_OBSTACLE")
	resized.connect(queue_redraw)
	return true


func is_challenge_valid() -> bool:
	return collision_usec >= 600000 and collision_usec < context.duration_ms * 1000 \
		and (is_safe(starting_lane - 1) or is_safe(starting_lane + 1))


func advance_active(active_usec: int) -> void:
	if not _active or _suspended or active_usec == elapsed_usec:
		return
	elapsed_usec = active_usec
	queue_redraw()
	if elapsed_usec >= collision_usec:
		fail(&"ROUND_COLLISION")


func is_safe(lane: int) -> bool:
	return lane >= 0 and lane < LANE_COUNT and absi(lane - starting_lane) == 1 and lane != blocked_neighbor


func _lane_x(lane: int) -> float:
	return (float(lane) + 0.5) * size.x / LANE_COUNT


func _draw() -> void:
	if size.x < 48.0 or size.y < 48.0:
		return
	var lane_width: float = size.x / LANE_COUNT
	var radius: float = minf(lane_width, size.y * 0.12) * 0.34
	var player_y: float = size.y * 0.80
	for lane: int in range(LANE_COUNT):
		var surface := Rect2(lane * lane_width + 5.0, size.y * 0.26, lane_width - 10.0, size.y * 0.67)
		draw_rect(surface, SURFACE)
		var center := Vector2(_lane_x(lane), player_y)
		if is_safe(lane):
			draw_circle(center, radius * 1.2, PRIMARY, false, 5.0, true)
		elif lane == blocked_neighbor:
			_draw_obstacle(center, radius)
	var progress: float = clampf(float(elapsed_usec) / maxf(collision_usec, 1), 0.0, 1.0)
	var obstacle_y: float = lerpf(size.y * 0.33, player_y - radius * 1.9, progress)
	_draw_obstacle(Vector2(_lane_x(starting_lane), obstacle_y), radius)
	draw_circle(Vector2(_lane_x(player_lane), player_y), radius, Color.WHITE, true, -1.0, true)


func _draw_obstacle(center: Vector2, radius: float) -> void:
	var corner := Vector2.ONE * radius
	draw_rect(Rect2(center - corner, corner * 2.0), DANGER)
	var stroke: float = radius * 0.49
	draw_line(center - Vector2.ONE * stroke, center + Vector2.ONE * stroke, SURFACE, 6.0, true)
	draw_line(center + Vector2(-stroke, stroke), center + Vector2(stroke, -stroke), SURFACE, 6.0, true)


func submit_input(input: InputEvent) -> void:
	var direction: Vector2i = _swipe.accept(input, self, context.active_elapsed_usec())
	if direction == Vector2i.ZERO:
		return
	if direction.x == 0 or player_lane + direction.x not in range(LANE_COUNT):
		fail(&"ROUND_WRONG_DIRECTION")
		return
	player_lane += direction.x
	queue_redraw()
	if is_safe(player_lane):
		note_reaction(_swipe.accepted_start_usec)
		finish()
	else:
		fail(&"ROUND_COLLISION")


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_swipe.reset()


func cancel() -> void:
	super()
	_swipe.reset()

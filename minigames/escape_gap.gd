class_name EscapeGap
extends BaseMiniGame

const LANES: int = 3

var safe_lane: int
var _feedback: Tween
var _travel: float


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	safe_lane = rng.randi_range(0, LANES - 1)
	ChallengePrompt.mount(self, "FIND_SAFE_GAP")
	resized.connect(queue_redraw)
	return true


func is_challenge_valid() -> bool:
	return safe_lane >= 0 and safe_lane < LANES


func lane_rect(index: int) -> Rect2:
	var width: float = size.x / LANES
	return Rect2(Vector2(width * index, size.y * 0.24), Vector2(width, size.y * 0.71))


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	for index: int in range(LANES):
		var lane: Rect2 = lane_rect(index)
		draw_rect(lane.grow(-6.0), DesignTokens.SURFACE)
		var barrier := Rect2(Vector2(lane.position.x + 6.0, size.y * 0.57), Vector2(lane.size.x - 12.0, size.y * 0.10))
		if index == safe_lane:
			DirectionIndicator.draw_arrow(self, barrier.get_center(), Vector2i.DOWN,
				minf(barrier.size.y * 0.75, lane.size.x * 0.44), DesignTokens.PRIMARY)
		elif barrier.has_area():
			draw_rect(barrier, DesignTokens.ACCENT)
	var start := Vector2(size.x * 0.5, size.y * 0.38)
	var aligned := Vector2(lane_rect(safe_lane).get_center().x, start.y)
	var bottom := Vector2(aligned.x, size.y * 0.83)
	var center: Vector2 = start.lerp(aligned, _travel * 2.0) if _travel < 0.5 else aligned.lerp(bottom, _travel * 2.0 - 1.0)
	draw_circle(center, minf(size.x, size.y) * 0.055, Color.WHITE, true, -1.0, true)


func submit_input(input: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, input)
	for index: int in range(LANES):
		if not lane_rect(index).has_point(point):
			continue
		if index != safe_lane:
			fail(&"ROUND_WRONG_LANE")
			return
		if reduced_motion:
			_animate(1.0)
		else:
			_feedback = create_tween()
			_feedback.tween_method(_animate, 0.0, 1.0, 0.32)
		finish()
		return


func _animate(progress: float) -> void:
	_travel = progress
	queue_redraw()


func cleanup() -> void:
	if _feedback != null:
		_feedback.kill()
		_feedback = null

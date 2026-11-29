class_name HoldRelease
extends BaseMiniGame

const TRACK: Color = Color("#202231")
const INK: Color = Color("#F4F5FA")
const WINDOW: Color = Color("#79E8B0")
const START_ANGLE: float = -PI * 0.5

var window_usec: Vector2i
var _scale_usec: int
var _hold_started_usec: int = -1
var _last_hold_usec: int = 0
var _pointer := PointerTracker.new()


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	var duration_usec: int = mini(context.duration_ms, 1000) * 1000
	var midpoint: int = roundi(rng.randf_range(0.35, 0.42) * duration_usec)
	var difficulty: float = clampf(float(context.difficulty - 3) / 7.0, 0.0, 1.0)
	var tolerance: int = roundi(lerpf(0.16, 0.10, difficulty) * duration_usec)
	window_usec = Vector2i(midpoint - tolerance, midpoint + tolerance)
	_scale_usec = maxi(1, roundi(duration_usec * 0.72))
	ChallengePrompt.mount(self, "HOLD_RELEASE")
	resized.connect(queue_redraw)
	set_process(false)
	return true


func reaction_cue_usec() -> int:
	return -1


func is_challenge_valid() -> bool:
	return window_usec.x > 0 and window_usec.y < context.duration_ms * 1000 and window_usec.x < window_usec.y


func target_center() -> Vector2:
	return size * Vector2(0.5, 0.57)


func _target_radius() -> float:
	return minf(size.x, size.y) * 0.24


func _angle(elapsed_usec: int) -> float:
	return START_ANGLE + TAU * clampf(float(elapsed_usec) / _scale_usec, 0.0, 1.0)


func _draw() -> void:
	var radius: float = _target_radius()
	if radius < 1.0:
		return
	var center: Vector2 = target_center()
	draw_circle(center, radius, TRACK, true, -1.0, true)
	var ring: float = radius * 0.85
	var stroke: float = radius * 0.055
	draw_arc(center, ring, START_ANGLE, START_ANGLE + TAU, 72, INK, stroke, true)
	draw_arc(center, ring, _angle(window_usec.x), _angle(window_usec.y), 32, WINDOW, stroke * 2.2, true)
	_draw_tick(center, ring, stroke, _angle(window_usec.x))
	_draw_tick(center, ring, stroke, _angle(window_usec.y))
	var hand_angle: float = _angle(_last_hold_usec)
	if _last_hold_usec > 0:
		draw_arc(center, ring - stroke * 2.8, START_ANGLE, hand_angle, 60, INK, stroke * 0.46, true)
	var hand: Vector2 = Vector2.from_angle(hand_angle)
	draw_line(center, center + hand * ring, INK, stroke * 0.62, true)
	draw_circle(center + hand * ring, stroke * 0.75, INK, true, -1.0, true)
	draw_circle(center, stroke, WINDOW, true, -1.0, true)


func _draw_tick(center: Vector2, ring: float, stroke: float, angle: float) -> void:
	var direction: Vector2 = Vector2.from_angle(angle)
	draw_line(center + direction * (ring - stroke * 1.6),
		center + direction * (ring + stroke * 1.6), INK, stroke * 0.48, true)


func _process(_delta: float) -> void:
	_last_hold_usec = context.active_elapsed_usec() - _hold_started_usec
	queue_redraw()


func submit_input(input: InputEvent) -> void:
	match _pointer.consume(self, input):
		PointerTracker.Phase.PRESS:
			if _pointer.point.distance_squared_to(target_center()) > pow(_target_radius(), 2.0):
				_pointer.reset()
				return
			_hold_started_usec = context.active_elapsed_usec()
			_last_hold_usec = 0
			set_process(true)
			queue_redraw()
		PointerTracker.Phase.RELEASE:
			if _hold_started_usec < 0:
				return
			if not Rect2(Vector2.ZERO, size).has_point(_pointer.point):
				_reset_contact(true)
				return
			_last_hold_usec = context.active_elapsed_usec() - _hold_started_usec
			_hold_started_usec = -1
			set_process(false)
			queue_redraw()
			if _last_hold_usec < window_usec.x:
				fail(&"ROUND_EARLY_RELEASE")
			elif _last_hold_usec > window_usec.y:
				fail(&"ROUND_LATE_RELEASE")
			else:
				finish()
		PointerTracker.Phase.CANCEL:
			_reset_contact(true)


func _reset_contact(clear_progress: bool) -> void:
	_pointer.reset()
	_hold_started_usec = -1
	set_process(false)
	if clear_progress:
		_last_hold_usec = 0
	queue_redraw()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	if suspended:
		_reset_contact(true)


func cancel() -> void:
	super()
	_reset_contact(false)

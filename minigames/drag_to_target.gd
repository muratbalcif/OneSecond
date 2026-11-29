class_name DragToTarget
extends BaseMiniGame

const SURFACE: Color = Color("#202231")
const PRIMARY: Color = Color("#79E8B0")
const WRONG: Color = Color("#FF647C")
const INK: Color = Color("#F4F5FA")

var _origin_x: float
var _pickup_usec: int
var _drop_y: float
var _vertical_travel: float
var _correct_left: bool
var _offset_ratio: Vector2
var _position_ratio: Vector2 = Vector2.INF
var _pointer := PointerTracker.new()


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_correct_left = rng.randi_range(0, 1) == 0
	_origin_x = rng.randf_range(0.39, 0.61)
	_drop_y = rng.randf_range(0.36, 0.42)
	_vertical_travel = rng.randf_range(0.25, 0.33)
	ChallengePrompt.mount(self, "DRAG_TO_TARGET")
	resized.connect(queue_redraw)
	return true


func is_challenge_valid() -> bool:
	return _origin_x > 0.3 and _origin_x < 0.7 and _drop_y > 0.3 and _drop_y < 0.5 \
		and _vertical_travel > 0.2 and _vertical_travel < 0.4


func _span() -> float:
	return minf(size.x, size.y)


func object_radius() -> float:
	return _span() * 0.106


func drop_radius() -> float:
	return _span() * 0.155


func destination_center(correct: bool) -> Vector2:
	return size * Vector2(0.26 if correct == _correct_left else 0.74, _drop_y)


func object_center() -> Vector2:
	if _position_ratio == Vector2.INF:
		return Vector2(_origin_x * size.x, _drop_y * size.y + _vertical_travel * _span())
	return _clamp_center(_position_ratio * size)


func _clamp_center(point: Vector2) -> Vector2:
	var margin: Vector2 = Vector2.ONE * object_radius()
	return point.clamp(margin, size - margin)


func _draw() -> void:
	var radius: float = object_radius()
	if radius < 1.0:
		return
	_draw_destination(destination_center(true), true)
	_draw_destination(destination_center(false), false)
	var center: Vector2 = object_center()
	draw_circle(center, radius, PRIMARY, true, -1.0, true)
	ProceduralShapeRenderer.draw_mark(self, 3, center, radius * 0.48, SURFACE)


func _draw_destination(center: Vector2, correct: bool) -> void:
	var radius: float = drop_radius()
	var stroke: float = radius * 0.045
	draw_circle(center, radius, SURFACE, true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 64, PRIMARY if correct else WRONG, stroke, true)
	if correct:
		ProceduralShapeRenderer.draw_mark(self, 3, center, radius * 0.32, INK)
	else:
		var diagonal: Vector2 = Vector2.ONE * radius * 0.27
		draw_line(center - diagonal, center + diagonal, INK, stroke * 1.2, true)
		diagonal.y = -diagonal.y
		draw_line(center - diagonal, center + diagonal, INK, stroke * 1.2, true)


func submit_input(input: InputEvent) -> void:
	match _pointer.consume(self, input):
		PointerTracker.Phase.PRESS:
			if _pointer.point.distance_squared_to(object_center()) > pow(object_radius(), 2.0) or _span() <= 0.0:
				_pointer.reset()
				return
			_pickup_usec = context.active_elapsed_usec()
			_offset_ratio = (_pointer.point - object_center()) / size
			report_progress()
		PointerTracker.Phase.MOVE:
			_move_object(_pointer.point)
		PointerTracker.Phase.RELEASE:
			_complete_drop(_pointer.point)
		PointerTracker.Phase.CANCEL:
			_return_to_start()


func _move_object(point: Vector2) -> void:
	if _span() <= 0.0:
		return
	_position_ratio = _clamp_center(point - _offset_ratio * size) / size
	queue_redraw()


func _complete_drop(point: Vector2) -> void:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		_return_to_start()
		return
	_move_object(point)
	var center: Vector2 = object_center()
	var tolerance_squared: float = pow(drop_radius(), 2.0)
	if center.distance_squared_to(destination_center(true)) <= tolerance_squared:
		note_reaction(_pickup_usec)
		finish()
	elif center.distance_squared_to(destination_center(false)) <= tolerance_squared:
		fail(&"ROUND_WRONG_DROP")
	else:
		_return_to_start()


func _return_to_start() -> void:
	_pointer.reset()
	_position_ratio = Vector2.INF
	queue_redraw()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	if suspended:
		_return_to_start()


func cancel() -> void:
	super()
	_pointer.reset()

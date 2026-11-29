class_name MovingTarget
extends BaseMiniGame

const PRIMARY: Color = Color("#79E8B0")
const SURFACE: Color = Color("#202231")

var trajectory_phase: Vector2
var _shown_center: Vector2
var _shown_elapsed_usec: int
var _speed_multiplier: float = 1.0


func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	trajectory_phase = Vector2(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
	if context.modifier != null and context.modifier.kind == ChallengeModifierDefinition.Kind.MOVEMENT:
		_speed_multiplier = 1.12
	ChallengePrompt.mount(self, "CATCH_TARGET")
	resized.connect(_layout)
	set_process(false)
	_layout()
	return true


func is_challenge_valid() -> bool:
	# The trajectory is analytically bounded by the inset rectangle, including on resize.
	return trajectory_phase.is_finite() and _speed_multiplier >= 1.0


func start() -> void:
	super()
	set_process(true)


func _process(_delta: float) -> void:
	_update_display()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	if suspended and _active:
		_update_display()


func cancel() -> void:
	super()
	set_process(false)


func play_area() -> Rect2:
	return Rect2(Vector2(12.0, size.y * 0.25),
		Vector2(maxf(0.0, size.x - 24.0), maxf(0.0, size.y * 0.75 - 12.0)))


func target_radius() -> float:
	var area: Vector2 = play_area().size
	return minf(88.0, minf(area.x, area.y) * 0.19)


func center_at(elapsed_usec: int) -> Vector2:
	var radius: float = target_radius()
	var path: Rect2 = play_area().grow(-radius - 6.0)
	if not path.has_area():
		return play_area().get_center()
	var base_speed: float = minf(7.2, 3.0 + 0.55 * float(context.difficulty - 1))
	var speed: float = minf(8.0, base_speed * _speed_multiplier)
	var movement: float = elapsed_usec * 0.000001 * speed
	var wave := Vector2(sin(trajectory_phase.x + movement),
		sin(trajectory_phase.y + movement * 1.29))
	return path.position + (wave * 0.5 + Vector2.ONE * 0.5) * path.size


func _update_display() -> void:
	_shown_elapsed_usec = context.active_elapsed_usec()
	_layout()


func _layout() -> void:
	_shown_center = center_at(_shown_elapsed_usec)
	queue_redraw()


func _draw() -> void:
	var radius: float = target_radius()
	if radius <= 0.0:
		return
	draw_rect(play_area(), SURFACE)
	draw_circle(_shown_center, radius, PRIMARY, true, -1.0, true)
	draw_arc(_shown_center, radius * 0.55, 0.0, TAU, 40, SURFACE, 5.0, true)
	draw_circle(_shown_center, radius * 0.13, SURFACE, true, -1.0, true)


func submit_input(input: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, input)
	if not play_area().has_point(point):
		return
	_update_display()
	if point.distance_squared_to(_shown_center) <= target_radius() * target_radius():
		finish()
	else:
		fail(&"ROUND_MISSED_TARGET")

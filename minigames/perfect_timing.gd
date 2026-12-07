class_name PerfectTiming
extends BaseMiniGame

const PRIMARY: Color = Color("#79E8B0")
const SURFACE: Color = Color("#202231")
const INK: Color = Color("#F4F5FA")

var zone: Vector2
var _progress: float


func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	var center: float = rng.randf_range(0.40, 0.72)
	var width: float = clampf(0.32 - 0.025 * float(context.difficulty - 3), 0.16, 0.32)
	width = minf(width, 700.0 / context.duration_ms)
	zone = Vector2(center - width * 0.5, center + width * 0.5)
	ChallengePrompt.mount(self, prompt_key())
	resized.connect(queue_redraw)
	set_process(false)
	return true


func prompt_key() -> String:
	return "PERFECT_TIMING"


func reaction_cue_usec() -> int:
	return -1


func is_challenge_valid() -> bool:
	return zone.x > 0.0 and zone.y < 1.0 and (zone.y - zone.x) * context.duration_ms >= 150.0


func start() -> void:
	super()
	set_process(true)


func _process(_delta: float) -> void:
	_sync_indicator()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	if suspended and _active:
		_sync_indicator()


func cancel() -> void:
	super()
	set_process(false)


func play_area() -> Rect2:
	return Rect2(Vector2(12.0, size.y * 0.25),
		Vector2(maxf(0.0, size.x - 24.0), maxf(0.0, size.y * 0.75 - 12.0)))


func track_rect() -> Rect2:
	return Rect2(Vector2(size.x * 0.08, size.y * 0.55), Vector2(size.x * 0.84, 56.0))


func progress_at(elapsed_usec: int) -> float:
	return clampf(float(elapsed_usec) / float(context.duration_ms * 1000), 0.0, 1.0)


func _sync_indicator() -> void:
	_progress = progress_at(context.active_elapsed_usec())
	queue_redraw()


func _draw() -> void:
	var track: Rect2 = track_rect()
	if not track.has_area() or zone == Vector2.ZERO:
		return
	draw_rect(play_area(), SURFACE)
	draw_rect(track, Color("#141521"))
	draw_rect(track, INK, false, 3.0)
	var start_x: float = track.position.x + track.size.x * zone.x
	var end_x: float = track.position.x + track.size.x * zone.y
	var segment := Rect2(Vector2(start_x, track.position.y), Vector2(end_x - start_x, track.size.y))
	draw_rect(segment, PRIMARY)
	draw_rect(segment, INK, false, 5.0)
	for i: int in range(1, 5):
		var x: float = lerpf(start_x, end_x, i / 5.0)
		draw_line(Vector2(x, track.position.y + 9.0), Vector2(x, track.end.y - 9.0), SURFACE, 4.0)
	var indicator_x: float = track.position.x + track.size.x * _progress
	var marker := Rect2(Vector2(indicator_x - 7.0, track.position.y - 22.0), Vector2(14.0, track.size.y + 44.0))
	draw_rect(marker, INK)
	draw_rect(marker, SURFACE, false, 3.0)


func submit_input(input: InputEvent) -> void:
	if not play_area().has_point(TouchTarget.press(self, input)):
		return
	_sync_indicator()
	if _progress >= zone.x and _progress <= zone.y:
		finish()
	else:
		fail(&"ROUND_BAD_TIMING")

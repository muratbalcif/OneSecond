class_name DoubleTap
extends BaseMiniGame

var taps: int = 0
var _press_usec: int = -1
var _tracker := MultiTapTracker.new()
var _progress: ChallengePrompt


func prepare() -> bool:
	ChallengePrompt.mount(self, "TAP_TWICE")
	_progress = ChallengePrompt.mount(self, "")
	_progress.anchor_top = 0.79
	_progress.anchor_bottom = 0.97
	_refresh_progress()
	resized.connect(queue_redraw)
	return true


func _refresh_progress() -> void:
	_progress.show_instruction("%d/2" % taps, false)


func target_rect() -> Rect2:
	var side: float = minf(size.x, size.y) * 0.49
	return Rect2(Vector2(size.x * 0.5, size.y * 0.52) - Vector2.ONE * side * 0.5, Vector2.ONE * side)


func _draw() -> void:
	var target: Rect2 = target_rect()
	if not target.has_area():
		return
	draw_rect(target, Color("#202231"))
	draw_rect(target, Color("#79E8B0"), false, 7.0)
	var font: Font = get_theme_default_font()
	var font_size: int = roundi(target.size.x * 0.28)
	var text: String = "2×"
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline: float = (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, target.get_center() + Vector2(-width * 0.5, baseline), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


func submit_input(input: InputEvent) -> void:
	var point: Vector2 = _tracker.press(self, input)
	if _tracker.released:
		if target_rect().has_point(TouchTarget.local_point(self, input.position)):
			note_reaction(_press_usec)
			taps += 1
			_refresh_progress()
			if taps == 2:
				finish()
			else:
				report_progress()
	elif Rect2(Vector2.ZERO, size).has_point(point):
		if target_rect().has_point(point):
			_press_usec = context.active_elapsed_usec()
		else:
			fail(&"ROUND_WRONG_CHOICE")


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_tracker.reset()


func cancel() -> void:
	super()
	_tracker.reset()

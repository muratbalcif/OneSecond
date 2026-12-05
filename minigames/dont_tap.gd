class_name DontTap
extends BaseMiniGame


func prepare() -> bool:
	ChallengePrompt.mount(self, "DONT_TAP")
	resized.connect(queue_redraw)
	return true


func reaction_cue_usec() -> int:
	return -1


func deadline_policy() -> DeadlineOutcomePolicy:
	return DeadlineOutcomePolicy.SUCCESS_IF_UNTOUCHED


func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.57)
	var radius: float = minf(size.x, size.y) * 0.23
	if radius <= 0.0:
		return
	draw_circle(center, radius, Color("#202231"), true, -1.0, true)
	draw_circle(center, radius, Color("#FF647C"), false, 18.0, true)
	draw_line(center + Vector2(-0.68, -0.68) * radius,
		center + Vector2(0.68, 0.68) * radius, Color("#FF647C"), 18.0, true)


func submit_input(input: InputEvent) -> void:
	if Rect2(Vector2.ZERO, size).has_point(TouchTarget.press(self, input)):
		record_evidence(0, 0)
		fail(&"ROUND_FORBIDDEN_TAP")

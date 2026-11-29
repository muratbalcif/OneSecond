class_name SequenceTap
extends ChoiceGrid

var order: Array[int] = []
var completed_steps: int = 0
var _tracker := MultiTapTracker.new()


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	order = SeededChoiceGenerator.order(3 if context.difficulty >= 5 else 2, rng)
	build_grid("TAP_IN_ORDER")
	return true


func is_challenge_valid() -> bool:
	return order.size() in [2, 3] and order.count(0) == 1 and order.count(1) == 1 \
		and (order.size() == 2 or order.count(2) == 1)


func _layout() -> void:
	layout_choices(order.size(), 1, 0.25)


func draw_choice(index: int, cell: Rect2) -> void:
	var cleared: bool = order[index] < completed_steps
	draw_card(cell, COLORS[1] if cleared else COLORS[2])
	draw_label(str(order[index] + 1), cell.get_center(), roundi(cell.size.x * 0.42))
	if cleared:
		var mark: Vector2 = cell.position + cell.size * 0.17
		var span: float = cell.size.x * 0.08
		draw_line(mark - Vector2(span, 0), mark + Vector2(0, span), COLORS[1], 7.0, true)
		draw_line(mark + Vector2(0, span), mark + Vector2(span * 1.7, -span), COLORS[1], 7.0, true)


func submit_input(input: InputEvent) -> void:
	var index: int = choice_index(_tracker.press(self, input))
	if index < 0 or order[index] < completed_steps:
		return
	if order[index] != completed_steps:
		fail(&"ROUND_WRONG_SEQUENCE")
		return
	note_reaction(context.active_elapsed_usec())
	completed_steps += 1
	queue_redraw()
	if completed_steps == order.size():
		finish()
	else:
		report_progress()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_tracker.reset()


func cancel() -> void:
	super()
	_tracker.reset()

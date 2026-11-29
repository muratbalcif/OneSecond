class_name FindPair
extends ChoiceGrid

var marks: Array[int] = []
var selection := SelectionTracker.new()
var _tracker := MultiTapTracker.new()


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	var shapes: Array[int] = SeededChoiceGenerator.order(4, rng)
	var locations: Array[int] = SeededChoiceGenerator.order(4, rng)
	marks.resize(4)
	for index: int in range(4):
		marks[locations[index]] = shapes[maxi(0, index - 1)]
	build_grid("FIND_PAIR")
	return true


func _layout() -> void:
	layout_choices(2, 2, 0.23)


func draw_choice(index: int, cell: Rect2) -> void:
	var selected: bool = index == selection.first
	draw_card(cell, Color("#79E8B0") if selected else Color("#79A9FF"))
	ProceduralShapeRenderer.draw_mark(self, marks[index], cell.get_center(), cell.size.x * 0.26, COLORS[marks[index]])
	if selected:
		draw_circle(cell.position + Vector2.ONE * cell.size.x * 0.12, cell.size.x * 0.035, Color.WHITE, true, -1.0, true)


func submit_input(input: InputEvent) -> void:
	var index: int = choice_index(_tracker.press(self, input))
	if index < 0:
		return
	if marks.count(marks[index]) != 2:
		fail(&"ROUND_WRONG_PAIR")
	else:
		note_reaction(context.active_elapsed_usec())
		var first: bool = selection.first < 0
		if selection.remember(index):
			finish()
		elif first:
			queue_redraw()
			report_progress()


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_tracker.reset()


func cancel() -> void:
	super()
	_tracker.reset()

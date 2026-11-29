class_name MissingNumber
extends ChoiceGrid

var sequence: PackedInt32Array
var missing_index: int
var answers: PackedInt32Array
var _sequence_label: Label


func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	var max_step: int = clampi(context.difficulty - 1, 2, 4)
	var step: int = rng.randi_range(1, max_step)
	var first: int = rng.randi_range(1, 6)
	missing_index = rng.randi_range(1, 2)
	var tokens: PackedStringArray
	for i: int in range(4):
		var value: int = first + i * step
		sequence.append(value)
		tokens.append("?" if i == missing_index else str(value))
	var answer: int = sequence[missing_index]
	var start_value: int = maxi(1, answer - rng.randi_range(0, 3))
	for i: int in range(4):
		answers.append(start_value + i)
	for i: int in range(3, 0, -1):
		var other: int = rng.randi_range(0, i)
		var value: int = answers[i]
		answers[i] = answers[other]
		answers[other] = value
	correct_index = answers.find(answer)
	build_grid("FIND_MISSING_NUMBER")
	_sequence_label = Label.new()
	_sequence_label.text = "   ·   ".join(tokens)
	_sequence_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sequence_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sequence_label.add_theme_font_size_override("font_size", 60)
	_sequence_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sequence_label)
	_sequence_label.anchor_top = 0.22
	_sequence_label.anchor_right = 1.0
	_sequence_label.anchor_bottom = 0.33
	return true


func _layout() -> void:
	cells.clear()
	var side: float = minf(size.x * 0.43, size.y * 0.27)
	for i: int in range(4):
		var center := Vector2(size.x * (0.25 if i % 2 == 0 else 0.75), size.y * (0.50 if i < 2 else 0.81))
		cells.append(Rect2(center - Vector2.ONE * side / 2.0, Vector2.ONE * side))
	queue_redraw()


func draw_choice(index: int, cell: Rect2) -> void:
	draw_rect(cell, SURFACE)
	draw_rect(cell, Color("#79A9FF"), false, 3.0)
	draw_label(str(answers[index]), cell.get_center(), maxi(28, roundi(cell.size.x * 0.40)))

class_name NumericChallenge
extends ChoiceGrid

enum Operation { ADD, SUBTRACT, MULTIPLY }

var answer: int
var answers: Array[int] = []
var operation: Operation
var operands: Vector2i
var object_slots: Array[int] = []
var counting: bool


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	counting = context.definition.id == &"count_objects"
	if counting:
		answer = rng.randi_range(2, clampi(5 + context.difficulty - 2, 5, 8))
		object_slots = SeededChoiceGenerator.order(8, rng)
		object_slots.resize(answer)
	else:
		operation = rng.randi_range(0, Operation.MULTIPLY if context.difficulty >= 5 else Operation.SUBTRACT) as Operation
		operands = Vector2i(rng.randi_range(2, 9), rng.randi_range(1, 6))
		match operation:
			Operation.ADD:
				answer = operands.x + operands.y
			Operation.SUBTRACT:
				operands = Vector2i(maxi(operands.x, operands.y), mini(operands.x, operands.y))
				answer = operands.x - operands.y
			Operation.MULTIPLY:
				operands = Vector2i(rng.randi_range(2, 5), rng.randi_range(2, 5))
				answer = operands.x * operands.y
	answers = SeededChoiceGenerator.around(answer, 1 if counting else 0, rng)
	correct_index = answers.find(answer)
	build_grid("COUNT_OBJECTS" if counting else "QUICK_MATH")
	if not counting:
		var expression: Label = mount_reference(0.22, 0.42, 94)
		var operators: Array[String] = ["+", "−", "×"]
		expression.text = "%d %s %d" % [operands.x, operators[operation], operands.y]
	return true


func _layout() -> void:
	layout_choices(2, 2, 0.47 if counting else 0.42)


func object_rect(slot: int) -> Rect2:
	var step := Vector2(size.x * 0.17, size.y * 0.11)
	var row: int = 0 if slot < 4 else 1
	var center := Vector2(size.x * 0.245, size.y * 0.28) + Vector2(slot % 4, row) * step
	var side: float = minf(step.x, step.y) * 0.67
	return Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side)


func _draw() -> void:
	super()
	for slot: int in object_slots:
		var rect: Rect2 = object_rect(slot)
		ProceduralShapeRenderer.draw_mark(self, 0, rect.get_center(), rect.size.x * 0.5, COLORS[2])


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	draw_label(str(answers[index]), cell.get_center(), roundi(cell.size.x * 0.45))

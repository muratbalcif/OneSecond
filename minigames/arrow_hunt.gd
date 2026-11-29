class_name ArrowHunt
extends ChoiceGrid

var columns: int
var rows: int
var common_direction: Vector2i
var odd_direction: Vector2i


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	columns = 3 if context.difficulty >= 4 else 2
	rows = 3 if context.difficulty >= 5 else 2
	var direction_index: int = rng.randi_range(0, 3)
	common_direction = SwipeDirection.DIRECTIONS[direction_index]
	odd_direction = SwipeDirection.DIRECTIONS[(direction_index + rng.randi_range(1, 3)) % 4]
	correct_index = rng.randi_range(0, rows * columns - 1)
	build_grid("FIND_DIFFERENT_ARROW")
	return true


func _layout() -> void:
	layout_choices(columns, rows, 0.23)


func direction_at(index: int) -> Vector2i:
	return odd_direction if index == correct_index else common_direction


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	DirectionIndicator.draw_arrow(self, cell.get_center(), direction_at(index), cell.size.x * 0.63, COLORS[2])

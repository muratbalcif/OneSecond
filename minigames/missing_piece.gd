class_name MissingPiece
extends ChoiceGrid

var span: int
var hole: int
var symbols: Array[int] = []
var options: Array[int] = []
var pattern: Array[int] = []


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	span = 3 if context.difficulty >= 5 else 2
	symbols = SeededChoiceGenerator.order(4, rng)
	hole = rng.randi_range(0, span * span - 1)
	for row: int in range(span):
		for column: int in range(span):
			pattern.append(symbols[(row + column) % 2])
	options = SeededChoiceGenerator.order(4, rng)
	correct_index = options.find(pattern[hole])
	pattern[hole] = -1
	build_grid("FIND_MISSING_PIECE")
	return true


func _layout() -> void:
	layout_choices(2, 2, 0.50)


func _draw() -> void:
	super()
	if span == 0:
		return
	var side: float = minf(size.y * 0.22, size.x * 0.4) / span
	var top_left := Vector2((size.x - side * span) * 0.5, size.y * 0.24)
	for index: int in range(pattern.size()):
		var position_in_grid := Vector2(index % span, floori(float(index) / span))
		var tile := Rect2(top_left + position_in_grid * side, Vector2.ONE * side)
		draw_card(tile.grow(-4.0), COLORS[1] if index == hole else COLORS[2])
		if index == hole:
			draw_label("?", tile.get_center(), maxi(1, roundi(side * 0.55)))
		else:
			ProceduralShapeRenderer.draw_mark(self, pattern[index], tile.get_center(), side * 0.27, COLORS[1])


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	ProceduralShapeRenderer.draw_mark(self, options[index], cell.get_center(), cell.size.x * 0.25, COLORS[1])

class_name MirrorMatch
extends ChoiceGrid

const SPAN: int = 4
const FLIP_X: int = 1
const FLIP_Y: int = 2
const MOTIFS: Array[Array] = [
	[0, 1, 4, 8, 9, 14],
	[0, 4, 5, 6, 10, 11, 14],
	[0, 1, 2, 5, 9, 13, 14],
]

var reference: PackedInt32Array
var options: Array[PackedInt32Array] = []
var flip: int


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	var motif := PackedInt32Array(MOTIFS[rng.randi_range(0, MOTIFS.size() - 1)])
	reference = transform_motif(motif, rng.randi_range(0, 3))
	flip = FLIP_Y if context.difficulty >= 5 and rng.randi_range(0, 1) == 1 else FLIP_X
	for orientation: int in SeededChoiceGenerator.order(4, rng):
		if orientation == flip:
			correct_index = options.size()
		options.append(transform_motif(reference, orientation))
	build_grid("FIND_MIRROR_IMAGE")
	return true


static func transform_motif(tiles: PackedInt32Array, orientation: int) -> PackedInt32Array:
	var transformed: PackedInt32Array = []
	for tile: int in tiles:
		var x: int = tile % SPAN
		var y: int = floori(float(tile) / SPAN)
		if orientation & FLIP_X:
			x = SPAN - 1 - x
		if orientation & FLIP_Y:
			y = SPAN - 1 - y
		transformed.append(y * SPAN + x)
	transformed.sort()
	return transformed


func is_challenge_valid() -> bool:
	var reflected: PackedInt32Array = transform_motif(reference, flip)
	if reference == reflected or options.size() != 4 or correct_index not in range(4):
		return false
	for option: PackedInt32Array in options:
		if options.count(option) != 1:
			return false
	return options[correct_index] == reflected


func _layout() -> void:
	layout_choices(2, 2, 0.45)


func _draw() -> void:
	super()
	var span: float = minf(size.x * 0.20, size.y * 0.15)
	if span <= 0.0:
		return
	var center := Vector2(size.x * 0.5, size.y * 0.31)
	_draw_motif(reference, Rect2(center - Vector2.ONE * span / 2.0, Vector2.ONE * span), COLORS[1])
	var vertical: bool = flip == FLIP_X
	var axis: Vector2 = Vector2.DOWN if vertical else Vector2.RIGHT
	var origin: Vector2 = center + (Vector2.RIGHT if vertical else Vector2.DOWN) * span * 0.67 - axis * span * 0.5
	for segment: int in range(5):
		var from: Vector2 = origin + axis * span * segment / 5.0
		draw_line(from, from + axis * span * 0.12, COLORS[2], 6.0, true)


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	_draw_motif(options[index], cell.grow(-cell.size.x * 0.17), COLORS[1])


func _draw_motif(tiles: PackedInt32Array, box: Rect2, ink: Color) -> void:
	var side: float = box.size.x / SPAN
	if side <= 0.0:
		return
	for tile: int in tiles:
		var offset := Vector2(tile % SPAN, floori(float(tile) / SPAN)) * side
		draw_rect(Rect2(box.position + offset, Vector2.ONE * side).grow(-side * 0.045), ink)

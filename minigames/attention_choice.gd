class_name AttentionChoice
extends AdvancedChoice

## OS46 one-answer looking and recalling games: more_dots, tangled_lines, spot_difference, missing_object and
## linked_memory. The two memory games show their material only during the preview, before the timer starts.

const MARKS: int = ProceduralShapeRenderer.MARKS
const RECALL: Array[StringName] = [&"missing_object", &"linked_memory"]

var data: Dictionary = {}
var _revealed: bool = false


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	match _kind:
		&"more_dots": _dots(rng)
		&"tangled_lines": _lines(rng)
		&"spot_difference": _difference(rng)
		&"missing_object": _missing_object(rng)
		&"linked_memory": _linked(rng)
		_:
			return false
	build_grid(String(_kind).to_upper())
	return true


# --- Generation ----------------------------------------------------------------------------------------

func _dots(rng: RandomNumberGenerator) -> void:
	var fewer: int = rng.randi_range([3, 5, 8, 10][tier], [5, 8, 11, 14][tier])
	var more: int = fewer + [4, 3, 3, 2][tier]
	correct_index = rng.randi_range(0, 1)
	var sides: Array = []
	for index: int in 2:
		var dots: Array = []
		var slots: Array[int] = SeededChoiceGenerator.order(20, rng)
		for dot: int in more if index == correct_index else fewer:
			# 4 x 5 slots with a little jitter; mixed sizes, so covered area does not give the answer away.
			@warning_ignore("integer_division")
			dots.append(Vector3((slots[dot] % 4 + rng.randf_range(0.35, 0.65)) / 4.0,
				(slots[dot] / 4 + rng.randf_range(0.35, 0.65)) / 5.0, rng.randf_range(0.032, 0.056)))
		sides.append(dots)
	data = {"dots": sides}


func _lines(rng: RandomNumberGenerator) -> void:
	var count: int = [3, 4, 5, 5][tier]
	var ends: Array[int] = SeededChoiceGenerator.order(count, rng)
	var start: int = rng.randi_range(0, count - 1)
	if ends[start] == start:
		# The marked line always crosses to another column, otherwise there is nothing to follow.
		var other: int = (start + rng.randi_range(1, count - 1)) % count
		ends[start] = ends[other]
		ends[other] = start
	var bends: Array[float] = []
	for index: int in count:
		bends.append(rng.randf_range(0.35, 0.65) if tier < Tier.EXPERT else rng.randf_range(0.15, 0.85))
	data = {"ends": ends, "start": start, "bends": bends}
	correct_index = ends[start]


func _difference(rng: RandomNumberGenerator) -> void:
	var grid: Vector2i = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(4, 3)][tier]
	for index: int in grid.x * grid.y:
		shapes.append(rng.randi_range(0, MARKS - 1))
		item_colors.append(rng.randi_range(0, 3))
	correct_index = rng.randi_range(0, shapes.size() - 1)
	data = {"grid": grid, "changed": (shapes[correct_index] + rng.randi_range(1, MARKS - 1)) % MARKS}


func _missing_object(rng: RandomNumberGenerator) -> void:
	var count: int = [3, 4, 5, 6][tier]
	var marks: Array[int] = SeededChoiceGenerator.order(MARKS, rng)
	var shown: Array[int] = marks.slice(0, count)
	var gone: int = shown[rng.randi_range(0, count - 1)]
	var left: Array[int] = shown.filter(func(mark: int) -> bool: return mark != gone)
	var after: Array[int] = []
	for index: int in SeededChoiceGenerator.order(left.size(), rng):
		after.append(left[index])
	# Two marks that were never there and one that is still there: only memory separates them.
	var options: Array[int] = [gone, marks[count], marks[count + 1], left[0]]
	var order: Array[int] = SeededChoiceGenerator.order(4, rng)
	shapes.resize(4)
	for index: int in 4:
		shapes[order[index]] = options[index]
	correct_index = order[0]
	data = {"shown": shown, "after": after}


func _linked(rng: RandomNumberGenerator) -> void:
	var count: int = [2, 3, 3, 4][tier]
	var marks: Array[int] = SeededChoiceGenerator.order(MARKS, rng).slice(0, count)
	var digits: Array[int] = SeededChoiceGenerator.order(9, rng).slice(0, 4)
	var asked: int = rng.randi_range(0, count - 1)
	var order: Array[int] = SeededChoiceGenerator.order(4, rng)
	labels.resize(4)
	for index: int in 4:
		labels[order[index]] = str(digits[index] + 1)
	correct_index = order[asked]
	var pairs: Array = []
	for index: int in count:
		pairs.append([marks[index], digits[index] + 1])
	data = {"pairs": pairs, "asked": marks[asked]}


# --- Validation ----------------------------------------------------------------------------------------

func is_challenge_valid() -> bool:
	if correct_index < 0 or correct_index >= cells.size():
		return false
	match _kind:
		&"more_dots":
			return data["dots"][correct_index].size() >= data["dots"][1 - correct_index].size() + 2
		&"tangled_lines":
			var ends: Array = data["ends"]
			for index: int in ends.size():
				if ends.count(index) != 1:
					return false
			return ends[data["start"]] == correct_index and correct_index != data["start"]
		&"spot_difference":
			return data["changed"] != shapes[correct_index] and cells.size() == shapes.size()
		&"missing_object":
			var answers: int = 0
			for mark: int in shapes:
				answers += int(mark in data["shown"] and mark not in data["after"])
			return answers == 1 and shapes[correct_index] in data["shown"] and shapes[correct_index] not in data["after"] \
				and context.definition.minimum_preview_ms >= data["shown"].size() * 200
		&"linked_memory":
			var expected: int = 0
			for pair: Array in data["pairs"]:
				if pair[0] == data["asked"]:
					expected = pair[1]
			return labels.count(str(expected)) == 1 and labels[correct_index] == str(expected) \
				and context.definition.minimum_preview_ms >= data["pairs"].size() * 350
	return false


func start() -> void:
	_revealed = true
	super()
	queue_redraw()


# --- Layout and drawing --------------------------------------------------------------------------------

func _layout() -> void:
	if _kind in RECALL:
		super()
		return
	var head: float = minf(ArenaPremiumTheme.px(64.0), size.y * 0.16)
	place_band(_prompt, 0.0, head)
	var gap: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_GAP)
	var area := Rect2(Vector2(0.0, head + gap), Vector2(size.x, maxf(0.0, size.y - head - gap * 2.0)))
	cells.clear()
	match _kind:
		&"more_dots":
			var width: float = (area.size.x - gap) * 0.5
			var height: float = minf(area.size.y, width * 1.5)
			for index: int in 2:
				cells.append(Rect2(area.position + Vector2(index * (width + gap), 0.0), Vector2(width, height)))
		&"tangled_lines":
			var count: int = data["ends"].size()
			var side: float = minf(area.size.x / count * 0.9, area.size.y * 0.25)
			for index: int in count:
				cells.append(Rect2(Vector2(area.position.x + area.size.x * (index + 0.5) / count - side * 0.5, area.end.y - side),
					Vector2.ONE * side))
			_reference_rect = Rect2(area.position, Vector2(area.size.x, area.size.y - side))
		&"spot_difference":
			# Two stacked pictures; the answer cells are the lower one and the upper one mirrors them.
			var grid: Vector2i = data["grid"]
			var half: float = (area.size.y - gap) * 0.5
			var side: float = minf(area.size.x / grid.x, half / grid.y)
			var left: float = (size.x - side * grid.x) * 0.5
			for index: int in shapes.size():
				@warning_ignore("integer_division")
				cells.append(Rect2(Vector2(left + side * (index % grid.x), area.position.y + half + gap + side * (index / grid.x)),
					Vector2.ONE * side).grow(-side * 0.02))
			_reference_rect = Rect2(Vector2(0.0, half + gap), Vector2.ZERO)
	queue_redraw()


## Either picture can be tapped.
func choice_index(point: Vector2) -> int:
	var index: int = super(point)
	if index < 0 and _kind == &"spot_difference":
		return super(point + _reference_rect.position)
	return index


func _draw() -> void:
	if _kind in RECALL and not _revealed:
		_draw_memory()
		return
	super()
	var band: Rect2 = _reference_rect
	match _kind:
		&"tangled_lines": _draw_lines(band)
		&"missing_object": _draw_row(band, data["after"])
		&"linked_memory":
			ProceduralShapeRenderer.draw_mark(self, data["asked"], band.get_center(), band.size.y * 0.34, COLORS[3])


func _draw_memory() -> void:
	var frame := Rect2(_reference_rect.position, Vector2(size.x, maxf(0.0, size.y - _reference_rect.position.y)))
	if _kind == &"missing_object":
		_draw_row(Rect2(frame.position, Vector2(frame.size.x, frame.size.y * 0.6)), data["shown"])
		return
	var pairs: Array = data["pairs"]
	var height: float = minf(frame.size.y / pairs.size(), ArenaPremiumTheme.px(84.0))
	for index: int in pairs.size():
		var row := Rect2(frame.position + Vector2(frame.size.x * 0.12, height * index), Vector2(frame.size.x * 0.76, height)).grow(-height * 0.05)
		draw_card(row)
		ProceduralShapeRenderer.draw_mark(self, pairs[index][0], row.position + Vector2(row.size.x * 0.28, row.size.y * 0.5), height * 0.28, COLORS[3])
		draw_label(str(pairs[index][1]), row.position + Vector2(row.size.x * 0.72, row.size.y * 0.5), roundi(height * 0.5))


func _draw_row(band: Rect2, marks: Array) -> void:
	@warning_ignore("integer_division")
	var columns: int = marks.size() if marks.size() <= 3 else (marks.size() + 1) / 2
	var rows: int = ceili(marks.size() / float(columns))
	var step := Vector2(band.size.x / columns, band.size.y / rows)
	for index: int in marks.size():
		@warning_ignore("integer_division")
		var center: Vector2 = band.position + Vector2(index % columns + 0.5, index / columns + 0.5) * step
		ProceduralShapeRenderer.draw_mark(self, marks[index], center, minf(step.x, step.y) * 0.32, COLORS[2])


func _draw_lines(band: Rect2) -> void:
	var count: int = data["ends"].size()
	var dot: float = minf(band.size.x / count * 0.2, band.size.y * 0.06)
	for pass_index: int in 2:
		for index: int in count:
			var from := Vector2(band.position.x + band.size.x * (index + 0.5) / count, band.position.y + dot)
			var to := Vector2(band.position.x + band.size.x * (data["ends"][index] + 0.5) / count, band.end.y)
			var bend: float = data["bends"][index]
			var points := PackedVector2Array()
			for step: int in 41:
				points.append(from.bezier_interpolate(Vector2(from.x, lerpf(from.y, to.y, bend)),
					Vector2(to.x, lerpf(from.y, to.y, bend)), to, step / 40.0))
			if pass_index == 0:
				draw_polyline(points, Color.WHITE, dot * 0.42, true)
			draw_circle(from, dot, COLORS[3] if index == data["start"] else ArenaPremiumTheme.BORDER, true, -1.0, true)


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	match _kind:
		&"more_dots":
			for dot: Vector3 in data["dots"][index]:
				draw_circle(cell.position + Vector2(dot.x, dot.y) * cell.size, dot.z * cell.size.x, COLORS[2 + index % 2], true, -1.0, true)
		&"tangled_lines":
			draw_circle(cell.get_center(), cell.size.x * 0.24, COLORS[2], true, -1.0, true)
		&"spot_difference":
			var twin := Rect2(cell.position - _reference_rect.position, cell.size)
			draw_card(twin)
			var radius: float = cell.size.x * 0.32
			ProceduralShapeRenderer.draw_mark(self, shapes[index], twin.get_center(), radius, COLORS[item_colors[index]])
			ProceduralShapeRenderer.draw_mark(self, data["changed"] if index == correct_index else shapes[index],
				cell.get_center(), radius, COLORS[item_colors[index]])
		&"missing_object":
			ProceduralShapeRenderer.draw_mark(self, shapes[index], cell.get_center(), cell.size.y * 0.3, COLORS[2])
		&"linked_memory":
			draw_label(labels[index], cell.get_center(), answer_font())

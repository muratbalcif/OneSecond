class_name ReasoningChoice
extends AdvancedChoice

## OS46 one-answer number, logic and spatial games: dice_total, closest_number, balance_scale, gear_train,
## turn_compass, block_count and map_route. Generation is constructive, and validation solves the drawn
## question again from its data instead of trusting the generator.

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const TURNS: Dictionary = {"R": 1, "L": -1, "U": 2}
const PIPS: Array = [[4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8]]

## Everything the question shows, by name.
var data: Dictionary = {}


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	var key: String = String(_kind).to_upper()
	match _kind:
		&"dice_total":
			var dice: Array[int] = []
			for index: int in [2, 3, 4, 5][tier]:
				dice.append(rng.randi_range(1, 6))
			data = {"dice": dice}
			result = dice.reduce(func(sum: int, pip: int) -> int: return sum + pip, 0)
			_numeric_answers(rng, result)
		&"closest_number": _closest(rng)
		&"balance_scale":
			_balance(rng)
			key = "BALANCE_LIGHTEST" if data["lightest"] else "BALANCE_HEAVIEST"
		&"gear_train": _gears(rng)
		&"turn_compass":
			var turns: Array[String] = []
			for index: int in [1, 2, 3, 4][tier]:
				turns.append(["R", "L", "U"][rng.randi_range(0, 1 if tier < Tier.HARD else 2)])
			data = {"start": rng.randi_range(0, 3), "turns": turns}
			correct_index = heading()
		&"block_count":
			_blocks(rng)
			_numeric_answers(rng, result)
		&"map_route": _route(rng)
		_:
			return false
	build_grid(key)
	return true


# --- Generation ----------------------------------------------------------------------------------------

func _closest(rng: RandomNumberGenerator) -> void:
	var target: int = rng.randi_range(30, 70)
	var gap: int = [9, 6, 3, 2][tier]
	var distance: int = rng.randi_range(1, 4)
	var order: Array[int] = SeededChoiceGenerator.order(4, rng)
	labels.resize(4)
	for index: int in 4:
		labels[order[index]] = str(target + distance * (1 if rng.randi_range(0, 1) == 0 else -1))
		distance += gap + rng.randi_range(0, 1)
	correct_index = order[0]
	data = {"target": target}


## Marks are listed heaviest first; each scale compares neighbours, so the chain fixes one full order.
func _balance(rng: RandomNumberGenerator) -> void:
	var count: int = [2, 3, 4, 4][tier]
	var marks: Array[int] = SeededChoiceGenerator.order(ProceduralShapeRenderer.MARKS, rng).slice(0, count)
	var scales: Array = []
	for index: int in SeededChoiceGenerator.order(count - 1, rng):
		# [left, right]; the heavier pan hangs lower whichever side it is on.
		scales.append([marks[index], marks[index + 1], rng.randi_range(0, 1) == 1])
	data = {"scales": scales, "lightest": tier == Tier.EXPERT and rng.randi_range(0, 1) == 1}
	var answers: Array[int] = SeededChoiceGenerator.order(count, rng)
	for index: int in answers:
		shapes.append(marks[index])
	correct_index = answers.find(count - 1 if data["lightest"] else 0)


func _gears(rng: RandomNumberGenerator) -> void:
	var links: Array[String] = []
	for index: int in [2, 3, 4, 5][tier]:
		# A belt keeps the direction; touching gears reverse it.
		links.append("belt" if rng.randi_range(0, 2) == 0 else "mesh")
	data = {"clockwise": rng.randi_range(0, 1) == 1, "links": links}
	labels.assign(["", ""])
	correct_index = 0 if last_gear_clockwise() else 1


## Heights never rise towards the viewer, so the top of every column stays visible and can be counted.
func _blocks(rng: RandomNumberGenerator) -> void:
	var side := Vector2i([2, 2, 3, 3][tier], [2, 3, 3, 3][tier])
	var highest: int = [2, 2, 3, 4][tier]
	var heights: Array = []
	for row: int in side.y:
		var line: Array[int] = []
		for column: int in side.x:
			var limit: int = highest
			if row > 0:
				limit = mini(limit, heights[row - 1][column])
			if column > 0:
				limit = mini(limit, line[column - 1])
			line.append(limit if row + column == 0 else rng.randi_range(0, limit))
		heights.append(line)
	data = {"heights": heights}
	result = block_total()


func _route(rng: RandomNumberGenerator) -> void:
	var side: int = [3, 3, 4, 4][tier]
	var walk: Array[int] = MemorySequence.path(rng, side, [3, 4, 5, 6][tier])
	var steps: Array[int] = []
	for index: int in range(1, walk.size()):
		var move := Vector2i(walk[index] % side, walk[index] / side) - Vector2i(walk[index - 1] % side, walk[index - 1] / side)
		steps.append(DIRECTIONS.find(move))
	data = {"side": side, "start": walk[0], "steps": steps}
	correct_index = walk.back()


# --- Solving -------------------------------------------------------------------------------------------

func heading() -> int:
	var facing: int = data["start"]
	for turn: String in data["turns"]:
		facing = posmod(facing + TURNS[turn], 4)
	return facing


func last_gear_clockwise() -> bool:
	return data["clockwise"] == (data["links"].count("mesh") % 2 == 0)


func block_total() -> int:
	var total: int = 0
	for line: Array in data["heights"]:
		for height: int in line:
			total += height
	return total


func route_end() -> int:
	var side: int = data["side"]
	var cell := Vector2i(data["start"] % side, data["start"] / side)
	for step: int in data["steps"]:
		cell += DIRECTIONS[step]
		if cell.x < 0 or cell.y < 0 or cell.x >= side or cell.y >= side:
			return -1
	return cell.y * side + cell.x


func is_challenge_valid() -> bool:
	if correct_index < 0 or correct_index >= cells.size():
		return false
	match _kind:
		&"dice_total":
			var sum: int = 0
			for pip: int in data["dice"]:
				sum += pip
			return _unique_labels() and labels[correct_index] == str(sum)
		&"closest_number":
			var near: int = absi(int(labels[correct_index]) - data["target"])
			for index: int in labels.size():
				if index != correct_index and absi(int(labels[index]) - data["target"]) <= near:
					return false
			return _unique_labels()
		&"balance_scale":
			# The answer is the one mark that never loses (or never wins) a comparison.
			var candidates: Array[int] = shapes.duplicate()
			for scale: Array in data["scales"]:
				candidates.erase(scale[0] if data["lightest"] else scale[1])
			return candidates.size() == 1 and shapes[correct_index] == candidates[0]
		&"gear_train":
			return cells.size() == 2 and correct_index == (0 if last_gear_clockwise() else 1)
		&"turn_compass":
			return cells.size() == 4 and correct_index == heading()
		&"block_count":
			return _unique_labels() and block_total() >= 2 and labels[correct_index] == str(block_total())
		&"map_route":
			return route_end() == correct_index and correct_index != data["start"]
	return false


func _unique_labels() -> bool:
	var seen: Dictionary = {}
	for label: String in labels:
		seen[label] = true
	return seen.size() == labels.size()


# --- Layout and drawing --------------------------------------------------------------------------------

func _refresh_prompt() -> void:
	if _kind == &"closest_number":
		_prompt.show_instruction(tr("CLOSEST_NUMBER") % data["target"], false)


func _layout() -> void:
	if _kind == &"turn_compass":
		labels.assign(["", "", "", ""])
	if _kind != &"map_route":
		super()
		return
	var prompt_height: float = minf(ArenaPremiumTheme.px(64.0), size.y * 0.16)
	place_band(_prompt, 0.0, prompt_height)
	var strip: float = minf(ArenaPremiumTheme.px(62.0), size.y * 0.16)
	_reference_rect = Rect2(Vector2(0.0, prompt_height), Vector2(size.x, strip))
	layout_choices(data["side"], data["side"], (prompt_height + strip) / maxf(1.0, size.y))


func _draw() -> void:
	super()
	var band: Rect2 = _reference_rect
	if not band.has_area():
		return
	match _kind:
		&"dice_total":
			var count: int = data["dice"].size()
			var side: float = minf(band.size.y * 0.8, band.size.x / count * 0.86)
			for index: int in count:
				_draw_die(_slot(band, index, count), side, data["dice"][index])
		&"closest_number":
			draw_label(str(data["target"]), band.get_center(), roundi(band.size.y * 0.6))
		&"balance_scale":
			for index: int in data["scales"].size():
				_draw_scale(_slot(band, index, data["scales"].size()), band.size / Vector2(data["scales"].size(), 1.0), data["scales"][index])
		&"gear_train": _draw_gears(band)
		&"turn_compass":
			var count: int = data["turns"].size() + 1
			var span: float = minf(band.size.y * 0.8, band.size.x / count * 0.8)
			DirectionIndicator.draw_arrow(self, _slot(band, 0, count), DIRECTIONS[data["start"]], span, COLORS[3])
			for index: int in data["turns"].size():
				_draw_turn(_slot(band, index + 1, count), span * 0.34, data["turns"][index])
		&"block_count": _draw_blocks(band)
		&"map_route":
			for index: int in data["steps"].size():
				DirectionIndicator.draw_arrow(self, _slot(band, index, data["steps"].size()), DIRECTIONS[data["steps"][index]],
					minf(band.size.y * 0.8, band.size.x / data["steps"].size() * 0.8), COLORS[2])


static func _slot(band: Rect2, index: int, count: int) -> Vector2:
	return Vector2(band.position.x + band.size.x * (index + 0.5) / count, band.get_center().y)


func draw_choice(index: int, cell: Rect2) -> void:
	match _kind:
		&"gear_train":
			draw_card(cell)
			_draw_spin(cell.get_center(), cell.size.y * 0.3, index == 0, COLORS[2])
		&"turn_compass":
			draw_card(cell)
			DirectionIndicator.draw_arrow(self, cell.get_center(), DIRECTIONS[index], cell.size.y * 0.75, COLORS[2])
		&"map_route":
			draw_card(cell, COLORS[3] if index == data["start"] else ArenaPremiumTheme.BORDER)
			if index == data["start"]:
				draw_circle(cell.get_center(), cell.size.x * 0.2, COLORS[3], true, -1.0, true)
		&"balance_scale":
			draw_card(cell)
			ProceduralShapeRenderer.draw_mark(self, shapes[index], cell.get_center(), cell.size.y * 0.3, COLORS[2])
		_:
			draw_answer(labels[index], cell)


func _draw_die(center: Vector2, side: float, pips: int) -> void:
	draw_card(Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side), COLORS[2])
	for spot: int in PIPS[pips - 1]:
		@warning_ignore("integer_division")
		draw_circle(center + Vector2(spot % 3 - 1, spot / 3 - 1) * side * 0.26, side * 0.09, Color.WHITE, true, -1.0, true)


func _draw_scale(center: Vector2, frame: Vector2, scale: Array) -> void:
	var arm: float = minf(frame.x * 0.34, frame.y * 0.7)
	var drop: float = frame.y * 0.13
	var mark: float = minf(arm * 0.42, frame.y * 0.17)
	var left: int = scale[1] if scale[2] else scale[0]
	var right: int = scale[0] if scale[2] else scale[1]
	var tilt: float = -drop if scale[2] else drop
	var pivot: Vector2 = center + Vector2(0.0, frame.y * 0.12)
	var ends: Array[Vector2] = [pivot + Vector2(-arm, tilt), pivot + Vector2(arm, -tilt)]
	draw_line(ends[0], ends[1], Color.WHITE, frame.y * 0.035, true)
	draw_line(pivot, pivot + Vector2(0.0, frame.y * 0.3), Color.WHITE, frame.y * 0.035, true)
	ProceduralShapeRenderer.draw_mark(self, left, ends[0] - Vector2(0.0, mark * 1.2), mark, COLORS[2])
	ProceduralShapeRenderer.draw_mark(self, right, ends[1] - Vector2(0.0, mark * 1.2), mark, COLORS[2])


func _draw_gears(band: Rect2) -> void:
	var links: Array = data["links"]
	# Touching gears sit a diameter apart; a belt needs a visible gap.
	var width: float = 2.0
	for link: String in links:
		width += 2.0 if link == "mesh" else 3.0
	var radius: float = minf(band.size.y * 0.34, band.size.x / (width + 0.4))
	var center := Vector2(band.get_center().x - width * radius * 0.5 + radius, band.get_center().y)
	for index: int in links.size() + 1:
		var last: bool = index == links.size()
		var tone: Color = COLORS[3] if index == 0 else COLORS[2] if last else ArenaPremiumTheme.BORDER
		if not last and links[index] == "belt":
			var next: Vector2 = center + Vector2(radius * 3.0, 0.0)
			for side: float in [-0.55, 0.55]:
				draw_line(center + Vector2(0.0, radius * side), next + Vector2(0.0, radius * side), Color.WHITE, radius * 0.1, true)
		for tooth: int in 10:
			draw_circle(center + Vector2.from_angle(TAU * tooth / 10.0) * radius * 0.88, radius * 0.13, tone, true, -1.0, true)
		draw_circle(center, radius * 0.84, tone, true, -1.0, true)
		draw_circle(center, radius * 0.66, SURFACE, true, -1.0, true)
		if index == 0:
			_draw_spin(center, radius * 0.4, data["clockwise"], COLORS[3])
		elif last:
			draw_label("?", center, roundi(radius * 0.9))
		else:
			draw_circle(center, radius * 0.14, tone, true, -1.0, true)
		if not last:
			center.x += radius * (2.0 if links[index] == "mesh" else 3.0)


func _draw_spin(center: Vector2, radius: float, clockwise: bool, color: Color) -> void:
	var from: float = -PI * 0.85
	var to: float = PI * 0.55
	draw_arc(center, radius, from, to, 32, color, radius * 0.2, true)
	var tip: float = to if clockwise else from
	var along: Vector2 = Vector2.from_angle(tip + (PI * 0.5 if clockwise else -PI * 0.5))
	var head: Vector2 = center + Vector2.from_angle(tip) * radius
	var across := Vector2(-along.y, along.x) * radius * 0.36
	draw_colored_polygon(PackedVector2Array([head + along * radius * 0.6, head + across, head - across]), color)


## Quarter turn right, quarter turn left or a U-turn, drawn as a bent arrow.
func _draw_turn(center: Vector2, radius: float, turn: String) -> void:
	var width: float = radius * 0.26
	var across: float = 1.0 if turn != "L" else -1.0
	var foot: Vector2 = center + Vector2(-radius * 0.7 * across, radius * 0.9)
	var corner: Vector2 = center + Vector2(-radius * 0.7 * across, -radius * 0.45)
	var end: Vector2 = center + Vector2(radius * 0.55 * across, -radius * 0.45)
	draw_line(foot, corner, Color.WHITE, width, true)
	draw_line(corner - Vector2(width * 0.5 * across, 0.0), end, Color.WHITE, width, true)
	var forward := Vector2(across, 0.0)
	if turn == "U":
		draw_line(end, end + Vector2(0.0, radius * 0.8), Color.WHITE, width, true)
		end += Vector2(0.0, radius * 0.8)
		forward = Vector2.DOWN
	var side := Vector2(-forward.y, forward.x) * radius * 0.36
	draw_colored_polygon(PackedVector2Array([end + forward * radius * 0.55, end + side, end - side]), Color.WHITE)


func _draw_blocks(band: Rect2) -> void:
	var heights: Array = data["heights"]
	var rows: int = heights.size()
	var columns: int = heights[0].size()
	var highest: int = heights[0][0]
	var unit: float = minf(band.size.y * 0.94 / ((rows + columns) * 0.5 + highest), band.size.x * 0.9 / ((rows + columns) * 0.87))
	var right := Vector2(0.87, 0.5) * unit
	var down := Vector2(-0.87, 0.5) * unit
	var top := Vector2(0.0, -unit)
	var origin := Vector2(band.get_center().x - (columns - rows) * 0.435 * unit,
		band.get_center().y - ((rows + columns) * 0.5 - highest) * 0.5 * unit)
	for row: int in rows:
		for column: int in columns:
			for level: int in heights[row][column]:
				var base: Vector2 = origin + right * column + down * row + top * level
				var faces: Array = [[base + top, base + top + right, base + top + right + down, base + top + down, 0.0],
					[base + down, base + down + right, base + top + down + right, base + top + down, 0.28],
					[base + right, base + right + down, base + top + right + down, base + top + right, 0.5]]
				for face: Array in faces:
					var points := PackedVector2Array(face.slice(0, 4))
					draw_colored_polygon(points, COLORS[2].darkened(face[4]))
					points.append(points[0])
					draw_polyline(points, Color("#0C1022"), maxf(2.0, unit * 0.05), true)

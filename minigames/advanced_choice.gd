class_name AdvancedChoice
extends QuickChoice

## OS45 one-answer games with a drawn reference band: math_chain, symbol_decoder, missing_pattern,
## double_rule, logic_grid and visual_trap. Generation is constructive (no open-ended retries), so every seed
## yields exactly one correct answer. Mechanical tier comes from the round difficulty.

const Tier := MiniGameDefinition.Tier
const SMALL: float = 0.6
const SIZE_KEYS: Array[String] = ["SIZE_SMALL", "SIZE_BIG"]

var tier: int
## Drawn answers: shape, color and size per cell (empty for numeric games).
var item_colors: Array[int] = []
var item_scales: Array[float] = []
## math_chain: first value then signed steps ["+", 4]; symbol_decoder: symbol values and the expression.
var chain: Array = []
var symbol_values: Array[int] = []
var expression: Array[int] = []
var operators: Array[String] = []
var result: int
## missing_pattern: the visible sequence.
var pattern_shapes: Array[int] = []
var pattern_colors: Array[int] = []
## double_rule / logic_grid target description, rebuilt on locale change.
var rule_target: Array[int] = []
var logic: Array = []
## color_conflict_pro: colour of word text, ink, background and the side mark; pro_attribute is the one asked for.
var pro_colors: Array[int] = []
var pro_attribute: int
## rotating_shapes: the reference piece and every answer piece as cell lists.
var piece: Array[Vector2i] = []
var pieces: Array = []

const PRO_KEYS: Array[String] = ["COLOR_PRO_WORD", "COLOR_PRO_INK", "COLOR_PRO_BACKGROUND", "COLOR_PRO_MARK"]
## Chiral pieces: no rotation equals the mirror image, so a mirrored distractor is always wrong.
const PIECES: Array = [
	[Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)],
	[Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)],
	[Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)],
	[Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3)],
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)],
	[Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3)],
]


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	var key: String
	match _kind:
		&"math_chain":
			key = "MATH_CHAIN"
			_math_chain(rng)
		&"symbol_decoder":
			key = "SYMBOL_DECODER"
			_symbol_decoder(rng)
		&"missing_pattern":
			key = "MISSING_PATTERN"
			_missing_pattern(rng)
		&"double_rule":
			key = "DOUBLE_RULE"
			_double_rule(rng)
		&"logic_grid":
			key = "LOGIC_GRID"
			_logic_grid(rng)
		&"visual_trap":
			key = "VISUAL_TRAP"
			_visual_trap(rng)
		&"color_conflict_pro":
			_color_conflict_pro(rng)
			key = PRO_KEYS[pro_attribute]
		&"rotating_shapes":
			key = "ROTATING_SHAPES"
			_rotating_shapes(rng)
		_:
			return false
	build_grid(key)
	return true


func _wide() -> bool:
	return true


# --- Generation ----------------------------------------------------------------------------------------

func _math_chain(rng: RandomNumberGenerator) -> void:
	var steps: int = [2, 3, 3, 4][tier]
	var value: int = rng.randi_range(2, 9)
	chain = [value]
	for index: int in steps:
		var op: String = ["+", "−", "×"][rng.randi_range(0, 1 if tier == Tier.EASY else 2)]
		var operand: int = rng.randi_range(2, 3) if op == "×" else rng.randi_range(1, 9)
		# Easy and Normal stay non-negative; Hard and Expert may cross zero.
		if op == "−" and tier < Tier.HARD and operand > value:
			op = "+"
		value = _apply(value, op, operand)
		chain.append([op, operand])
	result = value
	_numeric_answers(rng, result)


func _symbol_decoder(rng: RandomNumberGenerator) -> void:
	var symbols: int = [2, 3, 3, 4][tier]
	var terms: int = [2, 3, 4, 4][tier]
	var shapes: Array[int] = SeededChoiceGenerator.order(4, rng)
	for index: int in symbols:
		symbol_values.append(rng.randi_range(1, 9))
	pattern_shapes = shapes.slice(0, symbols)
	for index: int in terms:
		# Every symbol appears at least once so the mapping is never decorative.
		expression.append(index if index < symbols else rng.randi_range(0, symbols - 1))
	var shuffled: Array[int] = SeededChoiceGenerator.order(terms, rng)
	var ordered: Array[int] = []
	for index: int in shuffled:
		ordered.append(expression[index])
	expression = ordered
	result = symbol_values[expression[0]]
	for index: int in range(1, terms):
		var op: String = "+" if tier < Tier.NORMAL or rng.randi_range(0, 2) > 0 else "−"
		# Below Hard the running total never goes negative.
		if op == "−" and tier < Tier.HARD and symbol_values[expression[index]] > result:
			op = "+"
		operators.append(op)
		result = _apply(result, op, symbol_values[expression[index]])
	_numeric_answers(rng, result)


func _missing_pattern(rng: RandomNumberGenerator) -> void:
	var shape_period: int = [2, 3, 2, 3][tier]
	var color_period: int = [1, 1, 3, 2][tier]
	var shape_cycle: Array[int] = SeededChoiceGenerator.order(4, rng).slice(0, shape_period)
	var color_cycle: Array[int] = SeededChoiceGenerator.order(4, rng).slice(0, color_period)
	for index: int in 5:
		pattern_shapes.append(shape_cycle[index % shape_period])
		pattern_colors.append(color_cycle[index % color_period])
	var answer := Vector2i(shape_cycle[5 % shape_period], color_cycle[5 % color_period])
	var other_shape: int = (answer.x + rng.randi_range(1, 3)) % 4
	var other_color: int = (answer.y + rng.randi_range(1, 3)) % 4
	# Hard and Expert distractors each keep one of the two rules, so both must be tracked.
	var wrong: Array[Vector2i] = [Vector2i(answer.x, other_color), Vector2i(other_shape, answer.y)]
	if tier >= Tier.HARD:
		wrong.append(Vector2i(other_shape, other_color))
	else:
		var third: int = (other_shape + 1) % 4 if (other_shape + 1) % 4 != answer.x else (other_shape + 2) % 4
		wrong.append(Vector2i(third, answer.y))
	_place_items(rng, answer, wrong)


func _double_rule(rng: RandomNumberGenerator) -> void:
	var sized: bool = tier >= Tier.HARD
	var count: int = 6 if tier == Tier.EXPERT else 4
	var target := Vector3i(rng.randi_range(0, 3), rng.randi_range(0, 3), rng.randi_range(0, 1) if sized else 1)
	rule_target.assign([target.x, target.y, target.z])
	var wrong: Array[Vector3i] = []
	var attempts: int = 0
	while wrong.size() < count - 1 and attempts < 64:
		attempts += 1
		var item := Vector3i(rng.randi_range(0, 3), rng.randi_range(0, 3), rng.randi_range(0, 1) if sized else 1)
		# Normal and above: every distractor shares at least one attribute with the target.
		var shared: int = int(item.x == target.x) + int(item.y == target.y) + int(sized and item.z == target.z)
		if item == target or item in wrong or (tier >= Tier.NORMAL and shared == 0):
			continue
		wrong.append(item)
	_place_sized(rng, target, wrong)


func _logic_grid(rng: RandomNumberGenerator) -> void:
	var color_a: int = rng.randi_range(0, 3)
	var color_b: int = (color_a + rng.randi_range(1, 3)) % 4
	var shape_a: int = rng.randi_range(0, 3)
	var shape_b: int = (shape_a + rng.randi_range(1, 3)) % 4
	match tier:
		Tier.EASY: logic = ["and", ["color", color_a], ["not", ["shape", shape_a]]]
		Tier.NORMAL: logic = ["and", ["shape", shape_a], ["not", ["color", color_a]]]
		Tier.HARD: logic = ["and", ["or", ["color", color_a], ["color", color_b]], ["not", ["shape", shape_a]]]
		_: logic = ["and", ["not", ["color", color_a]], ["and", ["not", ["shape", shape_a]], ["not", ["shape", shape_b]]]]
	var matching: Array[Vector2i] = []
	var others: Array[Vector2i] = []
	for shape: int in 4:
		for color: int in 4:
			var cell := Vector2i(shape, color)
			if _holds(logic, cell):
				matching.append(cell)
			else:
				others.append(cell)
	var answer: Vector2i = matching[rng.randi_range(0, matching.size() - 1)]
	var picks: Array[int] = SeededChoiceGenerator.order(others.size(), rng)
	var wrong: Array[Vector2i] = []
	for index: int in 3:
		wrong.append(others[picks[index]])
	_place_items(rng, answer, wrong)


func _visual_trap(rng: RandomNumberGenerator) -> void:
	var count: int = 4 if tier < Tier.HARD else 6
	var shape: int = rng.randi_range(0, 3)
	var color: int = rng.randi_range(0, 3)
	var odd_scale: float = [1.36, 1.24, 1.17, 1.12][tier]
	correct_index = rng.randi_range(0, count - 1)
	for index: int in count:
		shapes.append(shape)
		item_colors.append(color)
		item_scales.append(odd_scale if index == correct_index else 1.0)


func _color_conflict_pro(rng: RandomNumberGenerator) -> void:
	# Word, ink, background and (Expert) a side mark all use different colours, so each answer is unique.
	var attributes: int = [2, 3, 3, 4][tier]
	var order: Array[int] = SeededChoiceGenerator.order(4, rng)
	pro_colors = order.slice(0, attributes)
	if attributes < 3:
		pro_colors.append(-1)
	if attributes < 4:
		pro_colors.append(-1)
	pro_attribute = rng.randi_range(0, attributes - 1) if tier >= Tier.HARD else rng.randi_range(0, 1)
	var answers: Array[int] = SeededChoiceGenerator.order(4, rng)
	for color: int in answers:
		labels.append(COLOR_KEYS[color])
		item_colors.append(color)
	correct_index = answers.find(pro_colors[pro_attribute])


func _rotating_shapes(rng: RandomNumberGenerator) -> void:
	var pool: int = 2 if tier == Tier.EASY else 4 if tier < Tier.EXPERT else PIECES.size()
	var base_index: int = rng.randi_range(0, pool - 1) if tier < Tier.EXPERT else rng.randi_range(2, PIECES.size() - 1)
	var base: Array[Vector2i] = []
	base.assign(PIECES[base_index])
	piece = rotate_piece(base, rng.randi_range(0, 3))
	var answer: Array[Vector2i] = rotate_piece(base, rng.randi_range(1, 3))
	var wrong: Array = []
	# Easy: other pieces. Normal: one mirror. Hard and Expert: only mirrors and their rotations.
	var mirrors: int = [0, 1, 3, 3][tier]
	var mirrored: Array[Vector2i] = mirror_piece(base)
	for turns: int in 4:
		var candidate: Array[Vector2i] = rotate_piece(mirrored, turns)
		# Symmetric pieces repeat under rotation; never show two identical cards.
		if wrong.size() < mirrors and candidate not in wrong:
			wrong.append(candidate)
	var others: Array[int] = SeededChoiceGenerator.order(PIECES.size(), rng)
	for other: int in others:
		if wrong.size() == 3:
			break
		if other != base_index:
			var shape: Array[Vector2i] = []
			shape.assign(PIECES[other])
			wrong.append(rotate_piece(shape, rng.randi_range(0, 3)))
	var all: Array = [answer]
	all.append_array(wrong)
	var order: Array[int] = SeededChoiceGenerator.order(4, rng)
	pieces.resize(4)
	for index: int in 4:
		pieces[order[index]] = all[index]
		labels.append("")
	correct_index = order[0]


static func rotate_piece(cells_in: Array[Vector2i], turns: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = cells_in.duplicate()
	for turn: int in turns % 4:
		for index: int in out.size():
			out[index] = Vector2i(-out[index].y, out[index].x)
	return normalize_piece(out)


static func mirror_piece(cells_in: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in cells_in:
		out.append(Vector2i(-cell.x, cell.y))
	return normalize_piece(out)


static func normalize_piece(cells_in: Array[Vector2i]) -> Array[Vector2i]:
	var low := Vector2i(1 << 20, 1 << 20)
	for cell: Vector2i in cells_in:
		low = Vector2i(mini(low.x, cell.x), mini(low.y, cell.y))
	var out: Array[Vector2i] = []
	for cell: Vector2i in cells_in:
		out.append(cell - low)
	out.sort()
	return out


static func same_under_rotation(a: Array[Vector2i], b: Array) -> bool:
	var other: Array[Vector2i] = []
	other.assign(b)
	for turns: int in 4:
		if rotate_piece(a, turns) == normalize_piece(other):
			return true
	return false


func _numeric_answers(rng: RandomNumberGenerator, answer: int) -> void:
	var values: Array[int] = [answer]
	var offsets: Array[int] = [1, -1, 2, -2, 3, -3, 10, -10]
	var picks: Array[int] = SeededChoiceGenerator.order(offsets.size(), rng)
	for index: int in picks:
		if values.size() == 4:
			break
		var candidate: int = answer + offsets[index]
		if candidate not in values and (tier >= Tier.HARD or candidate >= 0):
			values.append(candidate)
	var order: Array[int] = SeededChoiceGenerator.order(4, rng)
	labels.resize(4)
	for index: int in 4:
		labels[order[index]] = str(values[index]).replace("-", "−")
	correct_index = order[0]


func _place_items(rng: RandomNumberGenerator, answer: Vector2i, wrong: Array[Vector2i]) -> void:
	var all: Array[Vector2i] = [answer]
	all.append_array(wrong)
	var order: Array[int] = SeededChoiceGenerator.order(all.size(), rng)
	shapes.resize(all.size())
	item_colors.resize(all.size())
	item_scales.resize(all.size())
	for index: int in all.size():
		shapes[order[index]] = all[index].x
		item_colors[order[index]] = all[index].y
		item_scales[order[index]] = 1.0
	correct_index = order[0]


func _place_sized(rng: RandomNumberGenerator, answer: Vector3i, wrong: Array[Vector3i]) -> void:
	var all: Array[Vector3i] = [answer]
	all.append_array(wrong)
	var order: Array[int] = SeededChoiceGenerator.order(all.size(), rng)
	shapes.resize(all.size())
	item_colors.resize(all.size())
	item_scales.resize(all.size())
	for index: int in all.size():
		shapes[order[index]] = all[index].y
		item_colors[order[index]] = all[index].x
		item_scales[order[index]] = 1.0 if all[index].z == 1 else SMALL
	correct_index = order[0]


static func _apply(value: int, op: String, operand: int) -> int:
	match op:
		"+": return value + operand
		"−": return value - operand
	return value * operand


static func _holds(rule: Array, cell: Vector2i) -> bool:
	match rule[0]:
		"and": return _holds(rule[1], cell) and _holds(rule[2], cell)
		"or": return _holds(rule[1], cell) or _holds(rule[2], cell)
		"not": return not _holds(rule[1], cell)
		"shape": return cell.x == rule[1]
	return cell.y == rule[1]


# --- Validation ----------------------------------------------------------------------------------------

func is_challenge_valid() -> bool:
	var count: int = maxi(labels.size(), maxi(shapes.size(), item_colors.size()))
	if correct_index < 0 or correct_index >= count or cells.size() != count:
		return false
	match _kind:
		&"math_chain", &"symbol_decoder":
			var unique: Dictionary = {}
			for label: String in labels:
				unique[label] = true
			return unique.size() == 4 and labels[correct_index] == str(result).replace("-", "−") \
				and (tier >= Tier.HARD or result >= 0)
		&"missing_pattern":
			var period_s: int = [2, 3, 2, 3][tier]
			var period_c: int = [1, 1, 3, 2][tier]
			var expected := Vector2i(pattern_shapes[5 - period_s], pattern_colors[5 - period_c])
			return _unique_items() and Vector2i(shapes[correct_index], item_colors[correct_index]) == expected
		&"double_rule":
			var hits: int = 0
			for index: int in count:
				if item_colors[index] == rule_target[0] and shapes[index] == rule_target[1] \
						and (tier < Tier.HARD or (item_scales[index] == 1.0) == (rule_target[2] == 1)):
					hits += 1
			return hits == 1 and _unique_sized()
		&"logic_grid":
			var hits: int = 0
			for index: int in count:
				hits += int(_holds(logic, Vector2i(shapes[index], item_colors[index])))
			return hits == 1 and _holds(logic, Vector2i(shapes[correct_index], item_colors[correct_index]))
		&"visual_trap":
			return item_scales.count(1.0) == count - 1 and item_scales[correct_index] > 1.0
		&"color_conflict_pro":
			var used: Array[int] = pro_colors.filter(func(color: int) -> bool: return color >= 0)
			var distinct: Dictionary = {}
			for color: int in used:
				distinct[color] = true
			return distinct.size() == used.size() and pro_colors[pro_attribute] >= 0 \
				and item_colors[correct_index] == pro_colors[pro_attribute] and item_colors.count(item_colors[correct_index]) == 1
		&"rotating_shapes":
			var hits: int = 0
			for index: int in 4:
				hits += int(same_under_rotation(piece, pieces[index]))
			return hits == 1 and same_under_rotation(piece, pieces[correct_index])
	return false


func _unique_items() -> bool:
	var seen: Dictionary = {}
	for index: int in shapes.size():
		seen[Vector2i(shapes[index], item_colors[index])] = true
	return seen.size() == shapes.size()


func _unique_sized() -> bool:
	var seen: Dictionary = {}
	for index: int in shapes.size():
		seen[Vector3(shapes[index], item_colors[index], item_scales[index])] = true
	return seen.size() == shapes.size()


# --- Text ----------------------------------------------------------------------------------------------

func _refresh_prompt() -> void:
	match _kind:
		&"double_rule":
			var color: String = tr(COLOR_KEYS[rule_target[0]])
			var shape: String = tr(SHAPE_KEYS[rule_target[1]])
			if tier >= Tier.HARD:
				_prompt.show_instruction(tr("DOUBLE_RULE_SIZED") % [tr(SIZE_KEYS[rule_target[2]]), color, shape], false)
			else:
				_prompt.show_instruction(tr("CHOOSE_COLOR_SHAPE") % [color, shape], false)
		&"logic_grid":
			_prompt.show_instruction(tr("LOGIC_GRID") % describe(logic), false)
		_:
			pass


func describe(rule: Array) -> String:
	match rule[0]:
		"and": return tr("LOGIC_AND") % [describe(rule[1]), describe(rule[2])]
		"or": return "(" + tr("LOGIC_OR") % [describe(rule[1]), describe(rule[2])] + ")"
		"not": return tr("LOGIC_NOT") % describe(rule[1])
		"shape": return tr(SHAPE_KEYS[rule[1]]).to_lower()
	return tr(COLOR_KEYS[rule[1]]).to_lower()


# --- Drawing -------------------------------------------------------------------------------------------

func _draw() -> void:
	super()
	var band: Rect2 = _reference_rect
	if not band.has_area():
		return
	match _kind:
		&"math_chain":
			var parts: Array[String] = [str(chain[0])]
			for step: Variant in chain.slice(1):
				parts.append("%s%d" % [step[0], step[1]])
			_draw_chips(band, parts)
		&"symbol_decoder":
			_draw_symbols(band)
		&"color_conflict_pro":
			_draw_pro(band)
		&"rotating_shapes":
			var side: float = band.size.y * 0.9
			_draw_piece(piece, Rect2(band.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), COLORS[2])
		&"missing_pattern":
			var step: float = band.size.x / 6.0
			var radius: float = minf(step * 0.34, band.size.y * 0.3)
			for index: int in 6:
				var center := Vector2(band.position.x + step * (index + 0.5), band.get_center().y)
				if index < 5:
					ProceduralShapeRenderer.draw_mark(self, pattern_shapes[index], center, radius, COLORS[pattern_colors[index]])
				else:
					draw_label("?", center, roundi(radius * 2.2))


func _draw_chips(band: Rect2, parts: Array[String]) -> void:
	var gap: float = ArenaPremiumTheme.px(6.0)
	var width: float = (band.size.x - gap * (parts.size() - 1)) / parts.size()
	var height: float = minf(band.size.y * 0.62, width * 0.9)
	for index: int in parts.size():
		var chip := Rect2(Vector2(band.position.x + index * (width + gap), band.get_center().y - height * 0.5), Vector2(width, height))
		draw_card(chip, COLORS[2] if index == 0 else ArenaPremiumTheme.BORDER)
		draw_label(parts[index], chip.get_center(), roundi(height * 0.46))


func _draw_symbols(band: Rect2) -> void:
	var key_row := Rect2(band.position, Vector2(band.size.x, band.size.y * 0.42))
	var slot: float = key_row.size.x / symbol_values.size()
	var radius: float = minf(slot * 0.16, key_row.size.y * 0.32)
	for index: int in symbol_values.size():
		var left := Vector2(key_row.position.x + slot * index + slot * 0.3, key_row.get_center().y)
		ProceduralShapeRenderer.draw_mark(self, pattern_shapes[index], left, radius, COLORS[2])
		draw_label("=%d" % symbol_values[index], left + Vector2(slot * 0.36, 0.0), roundi(radius * 1.6))
	var row := Rect2(Vector2(band.position.x, key_row.end.y), Vector2(band.size.x, band.size.y - key_row.size.y))
	var tokens: int = expression.size() * 2 - 1
	var step: float = row.size.x / tokens
	var mark: float = minf(step * 0.34, row.size.y * 0.32)
	for index: int in tokens:
		var center := Vector2(row.position.x + step * (index + 0.5), row.get_center().y)
		@warning_ignore("integer_division")
		var term: int = index / 2
		if index % 2 == 0:
			ProceduralShapeRenderer.draw_mark(self, pattern_shapes[expression[term]], center, mark, COLORS[3])
		else:
			draw_label(operators[term], center, roundi(mark * 1.8))


func _draw_pro(band: Rect2) -> void:
	var chip := Rect2(band.position + Vector2(band.size.x * 0.12, band.size.y * 0.1), Vector2(band.size.x * 0.76, band.size.y * 0.8))
	draw_rect(chip, COLORS[pro_colors[2]] if pro_colors[2] >= 0 else SURFACE)
	var font: Font = get_theme_default_font()
	var font_size: int = roundi(chip.size.y * 0.5)
	var word: String = tr(COLOR_KEYS[pro_colors[0]]).to_upper()
	var width: float = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var center: Vector2 = chip.get_center()
	var ink: Color = COLORS[pro_colors[1]] if pro_colors[1] >= 0 else Color.WHITE
	draw_string_outline(font, Vector2(center.x - width * 0.5, center.y + font_size * 0.35), word,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(font_size * 0.12), Color("#0C1022"))
	draw_string(font, Vector2(center.x - width * 0.5, center.y + font_size * 0.35), word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	if pro_colors[3] >= 0:
		ProceduralShapeRenderer.draw_mark(self, 2, Vector2(chip.end.x - chip.size.y * 0.32, chip.position.y + chip.size.y * 0.3),
			chip.size.y * 0.16, COLORS[pro_colors[3]])


func _draw_piece(cells_in: Array, frame: Rect2, color: Color) -> void:
	var extent := Vector2i.ZERO
	for cell: Vector2i in cells_in:
		extent = Vector2i(maxi(extent.x, cell.x), maxi(extent.y, cell.y))
	var unit: float = minf(frame.size.x, frame.size.y) / float(maxi(extent.x, extent.y) + 1)
	var origin: Vector2 = frame.get_center() - Vector2(extent + Vector2i.ONE) * unit * 0.5
	for cell: Vector2i in cells_in:
		draw_rect(Rect2(origin + Vector2(cell) * unit, Vector2.ONE * unit).grow(-unit * 0.06), color)


func draw_choice(index: int, cell: Rect2) -> void:
	if _kind == &"rotating_shapes":
		draw_card(cell)
		var side: float = minf(cell.size.x, cell.size.y) * 0.78
		_draw_piece(pieces[index], Rect2(cell.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side), COLORS[1])
		return
	if _kind == &"color_conflict_pro":
		draw_card(cell)
		draw_circle(cell.get_center(), minf(cell.size.x, cell.size.y) * 0.3, COLORS[item_colors[index]], true, -1.0, true)
		return
	if item_colors.is_empty():
		super(index, cell)
		return
	draw_card(cell)
	ProceduralShapeRenderer.draw_mark(self, shapes[index], cell.get_center(),
		minf(cell.size.x, cell.size.y) * 0.3 * item_scales[index], COLORS[item_colors[index]])

class_name ChoiceGrid
extends BaseMiniGame

const COLORS: Array[Color] = [DesignTokens.ERROR, DesignTokens.PRIMARY, DesignTokens.ACCENT, DesignTokens.REWARD]
const COLOR_KEYS: Array[String] = ["COLOR_RED", "COLOR_GREEN", "COLOR_BLUE", "COLOR_YELLOW"]
const SHAPE_KEYS: Array[String] = ["RULE_CIRCLE", "RULE_SQUARE", "RULE_TRIANGLE", "RULE_DIAMOND"]
const SURFACE: Color = DesignTokens.SURFACE

var correct_index: int
var cells: Array[Rect2] = []
var size_factors: Array[float] = []
var _prompt: ChallengePrompt
var _kind: StringName
var _color: int
var _choice_shapes: Array[int] = []
var _choice_colors: Array[int] = []
var _recall := MemoryPreviewController.new()
var _mirrored: bool = false


func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	correct_index = rng.randi_range(0, 3)
	_color = rng.randi_range(0, 3)
	_kind = context.definition.id
	var key: String
	match _kind:
		&"color_choice":
			key = "CHOOSE_COLOR"
		&"largest_shape":
			key = "CHOOSE_LARGEST"
		&"odd_shape":
			key = "CHOOSE_ODD"
		&"smallest_shape":
			key = "CHOOSE_SMALLEST"
		_:
			return false
	if context.modifier != null:
		match context.modifier.kind:
			ChallengeModifierDefinition.Kind.MIRROR_LAYOUT:
				_mirrored = true
			ChallengeModifierDefinition.Kind.MEMORY_PREVIEW:
				key = "REMEMBER_SHAPE"
				_choice_shapes = SeededChoiceGenerator.order(4, rng)
				_recall.reference = mount_reference(0.29, 0.78, 210)
				_recall.reference.text = ProceduralShapeRenderer.SYMBOLS[_choice_shapes[correct_index]]
				_recall.reference.hide()
			ChallengeModifierDefinition.Kind.DUAL_CONDITION:
				key = "CHOOSE_COLOR_SHAPE"
				_prepare_dual_condition(rng)
	for index: int in range(4):
		var factor: float = 1.0
		if _kind == &"largest_shape":
			factor = 1.25 if index == correct_index else 0.55 + 0.08 * index
		elif _kind == &"smallest_shape":
			factor = 0.43 if index == correct_index else 0.70 + 0.17 * index
		size_factors.append(factor)
	build_grid(key)
	return true


func _prepare_dual_condition(rng: RandomNumberGenerator) -> void:
	var colors: Array[int] = SeededChoiceGenerator.order(COLORS.size(), rng)
	var shapes: Array[int] = SeededChoiceGenerator.order(SHAPE_KEYS.size(), rng)
	_choice_colors = [colors[0], colors[0], colors[1], colors[1]]
	_choice_shapes = [shapes[0], shapes[1], shapes[0], shapes[1]]
	for values: Array in [_choice_colors, _choice_shapes]:
		var temporary: int = values[correct_index]
		values[correct_index] = values[0]
		values[0] = temporary


func is_challenge_valid() -> bool:
	if correct_index < 0 or correct_index >= cells.size():
		return false
	if not _choice_colors.is_empty():
		var correct_count: int = 0
		for index: int in range(cells.size()):
			if _choice_colors[index] == _choice_colors[correct_index] and _choice_shapes[index] == _choice_shapes[correct_index]:
				correct_count += 1
		return correct_count == 1
	if not _choice_shapes.is_empty():
		return _choice_shapes.count(_choice_shapes[correct_index]) == 1
	if _kind == &"largest_shape" or _kind == &"smallest_shape":
		var extreme: float = size_factors.max() if _kind == &"largest_shape" else size_factors.min()
		return size_factors[correct_index] == extreme and size_factors.count(extreme) == 1
	return true


func begin_preview() -> void:
	if _recall.reference != null:
		_recall.begin()


func start() -> void:
	super()
	if _recall.reference != null:
		_recall.activate()
		queue_redraw()


func build_grid(key: String) -> void:
	_prompt = ChallengePrompt.mount(self, key)
	_refresh_prompt()
	resized.connect(_layout)
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_prompt):
		_refresh_prompt()
		queue_redraw()


func _refresh_prompt() -> void:
	if _kind == &"color_choice":
		_prompt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		if _choice_colors.is_empty():
			_prompt.text = tr("CHOOSE_COLOR") % tr(COLOR_KEYS[correct_index])
		else:
			_prompt.text = tr("CHOOSE_COLOR_SHAPE") % [
				tr(COLOR_KEYS[_choice_colors[correct_index]]), tr(SHAPE_KEYS[_choice_shapes[correct_index]]),
			]


func _layout() -> void:
	cells.clear()
	var side: float = minf(size.x * 0.43, size.y * 0.34)
	for i: int in range(4):
		var left: bool = (i % 2 == 0) != _mirrored
		var center := Vector2(size.x * (0.25 if left else 0.75), size.y * (0.43 if i < 2 else 0.79))
		cells.append(Rect2(center - Vector2.ONE * side / 2.0, Vector2.ONE * side))
	queue_redraw()


func _draw() -> void:
	if _recall.reference != null and not _recall.showing_choices:
		return
	for i: int in range(cells.size()):
		if cells[i].has_area():
			draw_choice(i, cells[i])


func draw_choice(index: int, cell: Rect2) -> void:
	var center: Vector2 = cell.get_center()
	var radius: float = cell.size.x * 0.32 * size_factors[index]
	var color: Color = COLORS[index] if _kind == &"color_choice" else COLORS[_color]
	if not _choice_shapes.is_empty():
		if not _choice_colors.is_empty():
			var color_index: int = _choice_colors[index]
			draw_card(cell)
			ProceduralShapeRenderer.draw_mark(self, _choice_shapes[index], center - Vector2(0, cell.size.y * 0.13),
				cell.size.x * 0.22, COLORS[color_index])
			draw_label(tr(COLOR_KEYS[color_index]), center + Vector2(0, cell.size.y * 0.26),
				maxi(30, roundi(cell.size.x * 0.14)))
		else:
			ProceduralShapeRenderer.draw_mark(self, _choice_shapes[index], center, radius, color)
		return
	if _kind == &"odd_shape" and index == correct_index:
		draw_rect(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), color)
	else:
		draw_circle(center, radius, color, true, -1.0, true)
	if _kind == &"color_choice":
		draw_label(tr(COLOR_KEYS[index]), center + Vector2(0, radius + cell.size.x * 0.08),
			maxi(28, int(cell.size.x * 0.13)))


func draw_label(text: String, center: Vector2, font_size: int) -> void:
	var font: Font = get_theme_default_font()
	var baseline: float = center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(center.x - width / 2.0, baseline), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


func choice_index(point: Vector2) -> int:
	for i: int in range(cells.size()):
		if cells[i].has_point(point):
			return i
	return -1


func submit_input(input: InputEvent) -> void:
	var index: int = choice_index(TouchTarget.press(self, input))
	if index < 0:
		return
	if index == correct_index:
		finish()
	else:
		fail(&"ROUND_WRONG_CHOICE")


func layout_choices(columns: int, rows: int, top: float) -> void:
	cells.clear()
	var area := Rect2(Vector2(0.0, size.y * top), Vector2(size.x, size.y * (0.98 - top)))
	var step := area.size / Vector2(columns, rows)
	var side: float = minf(step.x, step.y) * 0.91
	for row: int in range(rows):
		for column: int in range(columns):
			var center: Vector2 = area.position + Vector2(column + 0.5, row + 0.5) * step
			cells.append(Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side))
	queue_redraw()


func mount_reference(top: float, bottom: float, font_size: int) -> Label:
	var reference := Label.new()
	reference.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reference.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reference.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reference.add_theme_font_size_override("font_size", font_size)
	add_child(reference)
	reference.anchor_right = 1.0
	reference.anchor_top = top
	reference.anchor_bottom = bottom
	return reference


func draw_card(cell: Rect2, border: Color = DesignTokens.ACCENT) -> void:
	draw_rect(cell, SURFACE)
	draw_rect(cell, border, false, 4.0)


func draw_color_choice(color_index: int, cell: Rect2) -> void:
	draw_card(cell)
	var center: Vector2 = cell.get_center()
	ProceduralShapeRenderer.draw_mark(self, color_index, center - Vector2(0, cell.size.y * 0.12),
		cell.size.x * 0.22, COLORS[color_index])
	draw_label(tr(COLOR_KEYS[color_index]), center + Vector2(0, cell.size.y * 0.27),
		maxi(30, roundi(cell.size.x * 0.14)))

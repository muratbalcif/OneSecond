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
var _marked_cell: Rect2 = Rect2()
var _marked_correct: bool = false
## 0 to 1 while the tapped card reacts. "_shown" keeps it out of the question fingerprint.
var _shown_reaction: float = 1.0:
	set(value):
		_shown_reaction = value
		queue_redraw()


func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	correct_index = rng.randi_range(0, 3)
	_color = rng.randi_range(0, 3)
	_kind = context.definition.id
	if competitive():
		# The catalog fixes the graded answer; Classic's own generator is not used for it.
		correct_index = int(context.challenge.get("expected", -1))
		_color = int(context.challenge.get("tint", 0))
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
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#171B30")
	panel.border_color = Color("#9669F49C")
	panel.set_border_width_all(ArenaPremiumTheme.px(1))
	panel.set_corner_radius_all(ArenaPremiumTheme.px(17))
	panel.content_margin_left = ArenaPremiumTheme.px(8)
	panel.content_margin_right = ArenaPremiumTheme.px(8)
	_prompt.add_theme_stylebox_override("normal", panel)
	_refresh_prompt()
	resized.connect(_layout)
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_prompt):
		_refresh_prompt()
		queue_redraw()


func _refresh_prompt() -> void:
	if _kind == &"color_choice":
		if _choice_colors.is_empty():
			_prompt.show_instruction(tr("CHOOSE_COLOR") % tr(COLOR_KEYS[correct_index]), false)
		else:
			_prompt.show_instruction(tr("CHOOSE_COLOR_SHAPE") % [
				tr(COLOR_KEYS[_choice_colors[correct_index]]), tr(SHAPE_KEYS[_choice_shapes[correct_index]]),
			], false)


## Instruction on top, then a 2×2 grid of square answer tiles directly beneath it, centred as one block.
func _layout() -> void:
	cells.clear()
	var gap: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_GAP)
	var prompt_height: float = ArenaPremiumTheme.px(72.0)
	var side: float = maxf(0.0, minf((size.x - gap) * 0.5, (size.y - prompt_height - gap * 3.0) * 0.5))
	var top: float = maxf(0.0, (size.y - prompt_height - gap * 3.0 - side * 2.0) * 0.4)
	if is_instance_valid(_prompt) and _recall.reference == null:
		place_band(_prompt, top, prompt_height)
	var origin := Vector2((size.x - side * 2.0 - gap) * 0.5, top + prompt_height + gap * 2.0)
	for i: int in range(4):
		var column: int = (i % 2) if not _mirrored else 1 - (i % 2)
		@warning_ignore("integer_division")
		cells.append(Rect2(origin + Vector2(column, i / 2) * (side + gap), Vector2.ONE * side))
	queue_redraw()


func _draw() -> void:
	if _recall.reference != null and not _recall.showing_choices:
		return
	for i: int in range(cells.size()):
		if not cells[i].has_area():
			continue
		var reacting: bool = _shown_reaction < 1.0 and cells[i] == _marked_cell
		if reacting:
			_react(cells[i].get_center())
		draw_choice(i, cells[i])
		if reacting:
			draw_set_transform(Vector2.ZERO)


## A right card swells once, a wrong one shakes; drawing only, so hit areas never move.
func _react(center: Vector2) -> void:
	if _marked_correct:
		var swell: float = 1.0 + 0.07 * sin(PI * _shown_reaction)
		draw_set_transform(center * (1.0 - swell), 0.0, Vector2.ONE * swell)
	else:
		draw_set_transform(Vector2(sin(_shown_reaction * TAU * 3.0) * ArenaPremiumTheme.px(5) * (1.0 - _shown_reaction), 0.0))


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
	draw_card(cell)
	if _kind == &"color_choice":
		center.y -= cell.size.y * 0.1
		radius = cell.size.x * 0.24
	if _kind == &"odd_shape" and index == correct_index:
		draw_rect(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), color)
	else:
		draw_circle(center, radius, color, true, -1.0, true)
	if _kind == &"color_choice":
		draw_label(tr(COLOR_KEYS[index]), center + Vector2(0, radius + cell.size.x * 0.12),
			ArenaPremiumTheme.game_font("secondary") + ArenaPremiumTheme.px(2.0))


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
	record_evidence(index, 0)
	mark_choice(index, index == correct_index)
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


## The tapped card turns green or red until the next round; every card drawn through draw_card shows it.
func mark_choice(index: int, correct: bool) -> void:
	_marked_cell = cells[index] if index >= 0 and index < cells.size() else Rect2()
	_marked_correct = correct
	queue_redraw()
	if not SettingsService.reduced_motion and _marked_cell.has_area() and is_inside_tree():
		_shown_reaction = 0.0
		create_tween().tween_property(self, "_shown_reaction", 1.0, 0.24)


func draw_card(cell: Rect2, border: Color = ArenaPremiumTheme.BORDER) -> void:
	if _marked_cell.has_area() and cell == _marked_cell:
		var tone: Color = ArenaPremiumTheme.SUCCESS if _marked_correct else ArenaPremiumTheme.DANGER
		var marked := ArenaPremiumTheme.answer_style(tone, ArenaPremiumTheme.GAME_SURFACE.lerp(tone, 0.22))
		marked.set_border_width_all(maxi(4, ArenaPremiumTheme.px(2.5)))
		marked.draw(get_canvas_item(), cell)
		return
	ArenaPremiumTheme.answer_style(border).draw(get_canvas_item(), cell)
	# Thin light along the top edge, inside the border.
	var inset := Vector2(ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_RADIUS), ArenaPremiumTheme.px(2.5))
	if cell.size.x > inset.x * 2.0:
		draw_line(cell.position + inset, cell.position + Vector2(cell.size.x - inset.x, inset.y), Color(1, 1, 1, 0.09), ArenaPremiumTheme.px(1))


## Full-width horizontal band at a fixed position (anchors and offsets, so no size override warnings).
func place_band(item: Control, top: float, height: float) -> void:
	item.anchor_left = 0.0
	item.anchor_right = 1.0
	item.anchor_top = 0.0
	item.anchor_bottom = 0.0
	item.offset_left = 0.0
	item.offset_right = 0.0
	item.offset_top = top
	item.offset_bottom = top + height


## 2×2 answer buttons (logical 82 px tall, 12 px gap) laid out from `top` downward, full width.
func layout_answer_buttons(top: float, count: int = 4) -> void:
	cells.clear()
	var gap: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_GAP)
	var height: float = minf(ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_HEIGHT), (size.y - top - gap) * 0.5)
	var width: float = (size.x - gap) * 0.5
	for index: int in range(count):
		@warning_ignore("integer_division")
		cells.append(Rect2(Vector2((index % 2) * (width + gap), top + (index / 2) * (height + gap)),
			Vector2(width, height)))
	queue_redraw()


func draw_answer(text: String, cell: Rect2) -> void:
	draw_card(cell)
	draw_label(text, cell.get_center(), answer_font())


## Answer text at the player's size, never taller than a short card allows.
func answer_font() -> int:
	var tallest: float = cells[0].size.y * 0.5 if not cells.is_empty() else INF
	return roundi(minf(ArenaPremiumTheme.game_font("answer") * ArenaPremiumTheme.game_scale, tallest))


func draw_color_choice(color_index: int, cell: Rect2) -> void:
	draw_card(cell)
	var center: Vector2 = cell.get_center()
	ProceduralShapeRenderer.draw_mark(self, color_index, center - Vector2(0, cell.size.y * 0.12),
		cell.size.x * 0.22, COLORS[color_index])
	draw_label(tr(COLOR_KEYS[color_index]), center + Vector2(0, cell.size.y * 0.27),
		maxi(30, roundi(cell.size.x * 0.14)))

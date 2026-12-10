class_name ColorConflict
extends ChoiceGrid

var word_index: int
var ink_index: int
var answers: Array[int] = []
var _word: Label
var _hint: Label


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	ink_index = rng.randi_range(0, 3)
	word_index = (ink_index + rng.randi_range(1, 3)) % 4
	answers = SeededChoiceGenerator.order(4, rng)
	if competitive():
		# Catalog: options in colour order, so the graded index is the ink colour.
		ink_index = int(context.challenge.get("expected", -1))
		word_index = int(context.challenge.get("word_index", -1))
		answers = [0, 1, 2, 3]
	correct_index = answers.find(ink_index)
	build_grid("CHOOSE_TEXT_COLOR")
	_prompt.add_theme_font_size_override("font_size", ArenaPremiumTheme.game_font("instruction"))
	_word = mount_reference(0.0, 0.0, ArenaPremiumTheme.game_font("expression"))
	_word.name = "Word"
	_word.add_theme_font_override("font", ArenaPremiumTheme.font(self, 0.8))
	_word.add_theme_color_override("font_color", COLORS[ink_index] if ink_index in range(4) else Color.WHITE)
	_hint = mount_reference(0.0, 0.0, ArenaPremiumTheme.game_font("secondary"))
	_hint.add_theme_color_override("font_color", ArenaPremiumTheme.TEXT_SECONDARY)
	_hint.text = "INK_SYMBOL_HINT"
	_refresh_prompt()
	_layout()
	return true


func is_challenge_valid() -> bool:
	return ink_index in range(4) and word_index in range(4) and word_index != ink_index and super()


func _refresh_prompt() -> void:
	if is_instance_valid(_word):
		_word.text = COLOR_KEYS[word_index]


## Instruction, the coloured word with its ink symbol, then 2×2 colour answers — one compact block.
func _layout() -> void:
	var prompt_height: float = ArenaPremiumTheme.px(64.0)
	var word_height: float = ArenaPremiumTheme.px(72.0)
	var hint_height: float = ArenaPremiumTheme.px(40.0)
	var answer_height: float = ArenaPremiumTheme.px(96.0)
	var gap: float = ArenaPremiumTheme.px(12.0)
	var block: float = prompt_height + word_height + hint_height + answer_height * 2.0 + gap * 4.0
	# Short arenas (16:9 phones under the HUD) shrink the whole block instead of clipping the answers.
	var fit: float = minf(1.0, size.y / block) if block > 0.0 else 1.0
	prompt_height *= fit
	word_height *= fit
	hint_height *= fit
	answer_height *= fit
	gap *= fit
	block *= fit
	var top: float = maxf(0.0, (size.y - block) * 0.4)
	var rows: Array[Array] = [[_prompt, prompt_height], [_word, word_height], [_hint, hint_height]]
	for row: Array in rows:
		var item: Control = row[0]
		if is_instance_valid(item):
			place_band(item, top, row[1])
		top += float(row[1]) + gap
	cells.clear()
	var width: float = (size.x - gap) * 0.5
	for index: int in range(4):
		@warning_ignore("integer_division")
		cells.append(Rect2(Vector2((index % 2) * (width + gap), top + (index / 2) * (answer_height + gap)),
			Vector2(width, answer_height)))
	queue_redraw()


func _draw() -> void:
	super()
	if is_instance_valid(_hint) and ink_index in range(4):
		var mark := Vector2(size.x * 0.5, _hint.position.y - ArenaPremiumTheme.px(4.0))
		ProceduralShapeRenderer.draw_mark(self, ink_index, mark, ArenaPremiumTheme.px(7.0), COLORS[ink_index])


## Wide answer button: colour symbol and colour name side by side, centred.
func draw_choice(index: int, cell: Rect2) -> void:
	var color_index: int = answers[index]
	draw_card(cell)
	var font_size: int = ArenaPremiumTheme.game_font("answer")
	var text: String = tr(COLOR_KEYS[color_index])
	var text_width: float = get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var mark_radius: float = ArenaPremiumTheme.px(11.0)
	var spacing: float = ArenaPremiumTheme.px(10.0)
	var left: float = cell.get_center().x - (mark_radius * 2.0 + spacing + text_width) * 0.5
	ProceduralShapeRenderer.draw_mark(self, color_index, Vector2(left + mark_radius, cell.get_center().y), mark_radius,
		COLORS[color_index])
	draw_label(text, Vector2(left + mark_radius * 2.0 + spacing + text_width * 0.5, cell.get_center().y), font_size)

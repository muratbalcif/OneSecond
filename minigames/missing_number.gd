class_name MissingNumber
extends ChoiceGrid

var sequence: PackedInt32Array
var missing_index: int
var answers: PackedInt32Array
var _sequence_label: RichTextLabel


func prepare() -> bool:
	if competitive():
		_prepare_from_challenge()
	else:
		_prepare_generated()
	build_grid("FIND_MISSING_NUMBER")
	_prompt.add_theme_font_size_override("font_size", ArenaPremiumTheme.game_font("instruction"))
	_sequence_label = RichTextLabel.new()
	_sequence_label.name = "Sequence"
	_sequence_label.bbcode_enabled = true
	_sequence_label.fit_content = true
	_sequence_label.scroll_active = false
	_sequence_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_sequence_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sequence_label.add_theme_font_size_override("normal_font_size", ArenaPremiumTheme.game_font("sequence"))
	_sequence_label.add_theme_font_size_override("bold_font_size", ArenaPremiumTheme.game_font("sequence"))
	_sequence_label.add_theme_color_override("default_color", ArenaPremiumTheme.TEXT)
	_sequence_label.text = "[center][b]%s[/b][/center]" % sequence_text()
	add_child(_sequence_label)
	_layout()
	return true


func _prepare_generated() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	var max_step: int = clampi(context.difficulty - 1, 2, 4)
	var step: int = rng.randi_range(1, max_step)
	var first: int = rng.randi_range(1, 6)
	missing_index = rng.randi_range(1, 2)
	for i: int in range(4):
		sequence.append(first + i * step)
	var answer: int = sequence[missing_index]
	var start_value: int = maxi(1, answer - rng.randi_range(0, 3))
	for i: int in range(4):
		answers.append(start_value + i)
	for i: int in range(3, 0, -1):
		var other: int = rng.randi_range(0, i)
		var value: int = answers[i]
		answers[i] = answers[other]
		answers[other] = value
	correct_index = answers.find(answer)


func _prepare_from_challenge() -> void:
	for value: Variant in context.challenge.get("sequence", []):
		sequence.append(int(value))
	missing_index = int(context.challenge.get("missing_index", -1))
	for label: Variant in context.challenge.get("labels", []):
		answers.append(int(str(label)))
	correct_index = int(context.challenge.get("expected", -1))


## "2  4  ?  8" with the gap as a highlighted question mark.
func sequence_text() -> String:
	var tokens: PackedStringArray = []
	for i: int in sequence.size():
		tokens.append("[color=#%s]?[/color]" % ArenaPremiumTheme.QUESTION_HIGHLIGHT.to_html(false)
			if i == missing_index else str(sequence[i]))
	return "   ".join(tokens)


func is_challenge_valid() -> bool:
	if sequence.size() != 4 or missing_index < 1 or missing_index > 2 or answers.size() != 4:
		return false
	if correct_index < 0 or correct_index > 3 or answers[correct_index] != sequence[missing_index]:
		return false
	for value: int in answers:
		if answers.count(value) != 1:
			return false
	return true


## Instruction, then the sequence, then the 2×2 answers directly beneath it — one compact block.
func _layout() -> void:
	var prompt_height: float = ArenaPremiumTheme.px(64.0)
	var sequence_height: float = ArenaPremiumTheme.px(72.0)
	var answers_height: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_HEIGHT * 2.0 + ArenaPremiumTheme.ANSWER_GAP)
	var gap: float = ArenaPremiumTheme.px(16.0)
	var top: float = maxf(0.0, (size.y - prompt_height - sequence_height - answers_height - gap * 2.0) * 0.4)
	if is_instance_valid(_prompt):
		place_band(_prompt, top, prompt_height)
	if is_instance_valid(_sequence_label):
		place_band(_sequence_label, top + prompt_height + gap, sequence_height)
	layout_answer_buttons(top + prompt_height + sequence_height + gap * 2.0)


func draw_choice(index: int, cell: Rect2) -> void:
	draw_answer(str(answers[index]), cell)

class_name WordColorMatch
extends BaseMiniGame

## Tap only when the colour word is printed in its own colour; otherwise wait it out.

var word_index: int
var ink_index: int
var matching: bool
var _word: Label


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	ink_index = rng.randi_range(0, 3)
	matching = rng.randi_range(0, 1) == 0
	word_index = ink_index if matching else (ink_index + rng.randi_range(1, 3)) % 4
	ChallengePrompt.mount(self, "TAP_IF_MATCH")
	_word = Label.new()
	_word.name = "Word"
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_word.add_theme_font_size_override("font_size", ArenaPremiumTheme.game_font("expression"))
	_word.add_theme_color_override("font_color", ChoiceGrid.COLORS[ink_index])
	_word.text = ChoiceGrid.COLOR_KEYS[word_index]
	add_child(_word)
	_word.anchor_right = 1.0
	_word.anchor_top = 0.4
	_word.anchor_bottom = 0.58
	resized.connect(queue_redraw)
	return true


func is_challenge_valid() -> bool:
	return ink_index in range(4) and word_index in range(4) and matching == (word_index == ink_index)


func reaction_cue_usec() -> int:
	return 0 if matching else -1


func deadline_policy() -> DeadlineOutcomePolicy:
	return DeadlineOutcomePolicy.FAILURE if matching else DeadlineOutcomePolicy.SUCCESS_IF_UNTOUCHED


func _draw() -> void:
	# Ink symbol keeps the rule readable without colour vision.
	ProceduralShapeRenderer.draw_mark(self, ink_index, Vector2(size.x * 0.5, size.y * 0.66),
		minf(size.x, size.y) * 0.04, ChoiceGrid.COLORS[ink_index])


func submit_input(input: InputEvent) -> void:
	if not Rect2(Vector2.ZERO, size).has_point(TouchTarget.press(self, input)):
		return
	record_evidence(0, 0)
	if matching:
		finish()
	else:
		fail(&"ROUND_FORBIDDEN_TAP")

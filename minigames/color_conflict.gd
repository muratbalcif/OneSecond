class_name ColorConflict
extends ChoiceGrid

var word_index: int
var ink_index: int
var answers: Array[int] = []
var _word: Label


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	ink_index = rng.randi_range(0, 3)
	word_index = (ink_index + rng.randi_range(1, 3)) % 4
	answers = SeededChoiceGenerator.order(4, rng)
	correct_index = answers.find(ink_index)
	build_grid("CHOOSE_TEXT_COLOR")
	_word = mount_reference(0.22, 0.36, 86)
	_word.add_theme_color_override("font_color", COLORS[ink_index])
	var hint: Label = mount_reference(0.40, 0.47, 32)
	hint.text = "INK_SYMBOL_HINT"
	_refresh_prompt()
	return true


func _refresh_prompt() -> void:
	if is_instance_valid(_word):
		_word.text = COLOR_KEYS[word_index]


func _layout() -> void:
	layout_choices(2, 2, 0.48)


func _draw() -> void:
	super()
	ProceduralShapeRenderer.draw_mark(self, ink_index, Vector2(size.x * 0.5, size.y * 0.38),
		minf(24.0, size.y * 0.02), COLORS[ink_index])


func draw_choice(index: int, cell: Rect2) -> void:
	draw_color_choice(answers[index], cell)

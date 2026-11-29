class_name MemoryChoice
extends ChoiceGrid

var answer: int
var answers: Array[int] = []
var preview := MemoryPreviewController.new()
var _color_game: bool


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_color_game = context.definition.id == &"color_memory"
	if _color_game:
		answer = rng.randi_range(0, 3)
		answers = SeededChoiceGenerator.order(4, rng)
	else:
		var high: bool = context.difficulty >= 5
		answer = rng.randi_range(10 if high else 1, 89 if high else 6)
		answers = SeededChoiceGenerator.around(answer, 10 if high else 1, rng)
	correct_index = answers.find(answer)
	build_grid("REMEMBER_COLOR" if _color_game else "REMEMBER_NUMBER")
	preview.reference = mount_reference(0.28, 0.80, 106)
	preview.reference.hide()
	_refresh_prompt()
	return true


func is_challenge_valid() -> bool:
	if not super() or not is_instance_valid(preview.reference) or answers.count(answer) != 1:
		return false
	for option: int in answers:
		if answers.count(option) != 1:
			return false
	return answers[correct_index] == answer


func _refresh_prompt() -> void:
	if not is_instance_valid(preview.reference):
		return
	if _color_game:
		preview.reference.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		preview.reference.text = "%s  %s" % [ProceduralShapeRenderer.SYMBOLS[answer], tr(COLOR_KEYS[answer])]
		preview.reference.add_theme_color_override("font_color", COLORS[answer])
	else:
		preview.reference.text = str(answer)


func begin_preview() -> void:
	preview.begin()


func start() -> void:
	super()
	preview.activate()
	queue_redraw()


func _draw() -> void:
	if preview.showing_choices:
		super()


func draw_choice(index: int, cell: Rect2) -> void:
	if _color_game:
		draw_color_choice(answers[index], cell)
	else:
		draw_card(cell)
		draw_label(str(answers[index]), cell.get_center(), roundi(cell.size.x * 0.45))

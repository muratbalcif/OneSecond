class_name RuleSwitch
extends ChoiceGrid

enum Rule { LARGEST, SMALLEST, CIRCLE, SQUARE, TRIANGLE, DIAMOND }

const KEYS: Array[String] = [
	"RULE_LARGEST", "RULE_SMALLEST", "RULE_CIRCLE", "RULE_SQUARE", "RULE_TRIANGLE", "RULE_DIAMOND",
]

var shapes: Array[int] = []
var ranks: Array[int] = []
var initial_rule: int
var final_rule: int
var switch_usec: int
var switched: bool = false
var _rule_label: Label
var _state_label: Label


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	shapes = SeededChoiceGenerator.order(4, rng)
	ranks = SeededChoiceGenerator.order(4, rng)
	initial_rule = rng.randi_range(0, KEYS.size() - 1)
	var initial_answer: int = answer_for(initial_rule)
	var alternatives: Array[int] = []
	for rule: int in range(KEYS.size()):
		if answer_for(rule) != initial_answer:
			alternatives.append(rule)
	final_rule = alternatives[rng.randi_range(0, alternatives.size() - 1)]
	correct_index = answer_for(final_rule)
	switch_usec = rng.randi_range(170, 240) * 1000
	build_grid("FOLLOW_NEW_RULE")
	_rule_label = mount_reference(0.22, 0.33, 66)
	_rule_label.text = KEYS[initial_rule]
	_state_label = mount_reference(0.33, 0.43, 54)
	_state_label.text = "RULE_WAIT"
	_state_label.add_theme_color_override("font_color", COLORS[3])
	set_process(false)
	return true


func reaction_cue_usec() -> int:
	return switch_usec


func is_challenge_valid() -> bool:
	return correct_index >= 0 and answer_for(initial_rule) != correct_index \
		and switch_usec + 500000 <= context.duration_ms * 1000


func answer_for(rule: int) -> int:
	if rule == Rule.LARGEST:
		return ranks.find(3)
	if rule == Rule.SMALLEST:
		return ranks.find(0)
	return shapes.find(rule - Rule.CIRCLE)


func _layout() -> void:
	layout_choices(2, 2, 0.45)


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	# Keep adjacent ranks separated even when triangle and circle areas differ.
	var radius: float = cell.size.x * 0.112 * pow(1.43, ranks[index])
	ProceduralShapeRenderer.draw_mark(self, shapes[index], cell.get_center(), radius, COLORS[shapes[index]])


func start() -> void:
	super()
	set_process(true)


func _process(_delta: float) -> void:
	_update_rule()


func _update_rule() -> void:
	if switched or not _active or _suspended or context.active_elapsed_usec() < switch_usec:
		return
	switched = true
	_rule_label.text = KEYS[final_rule]
	_state_label.text = "RULE_ACTIVE"
	_state_label.add_theme_color_override("font_color", COLORS[1])
	set_process(false)


func submit_input(input: InputEvent) -> void:
	var point: Vector2 = TouchTarget.press(self, input)
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	_update_rule()
	if not switched:
		fail(&"ROUND_EARLY_TAP")
		return
	var index: int = choice_index(point)
	if index == correct_index:
		finish()
	elif index >= 0:
		fail(&"ROUND_WRONG_RULE")


func cancel() -> void:
	super()
	set_process(false)

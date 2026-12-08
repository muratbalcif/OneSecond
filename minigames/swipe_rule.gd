class_name SwipeRule
extends BaseMiniGame

## Swipe games where the direction comes from a rule: gaze, fruit/vegetable sorting, or colour bins.

const FOODS: Array[String] = [
	"FOOD_APPLE", "FOOD_BANANA", "FOOD_CHERRY", "FOOD_GRAPE",
	"FOOD_CARROT", "FOOD_POTATO", "FOOD_ONION", "FOOD_PEPPER",
]
const INK: Color = Color("#F4F5FA")
const FACE: Color = Color("#FFD166")

var expected: Vector2i
var item: int
var bins: Vector2i
var _kind: StringName
var _recognizer := SwipeRecognizer.new()
var _item_label: Label


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	var key: String
	match _kind:
		&"follow_the_eyes":
			key = "FOLLOW_EYES"
			expected = SwipeDirection.DIRECTIONS[rng.randi_range(0, 3)]
		&"sort_left_right":
			key = "SORT_FOOD"
			item = rng.randi_range(0, FOODS.size() - 1)
			expected = Vector2i.LEFT if item < 4 else Vector2i.RIGHT
			_item_label = Label.new()
			_item_label.name = "Item"
			_item_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_item_label.add_theme_font_size_override("font_size", ArenaPremiumTheme.game_font("expression"))
			_item_label.text = FOODS[item]
			add_child(_item_label)
			_item_label.anchor_right = 1.0
			_item_label.anchor_top = 0.4
			_item_label.anchor_bottom = 0.6
		&"opposite_color_side":
			key = "SORT_COLOR"
			var colors: Array[int] = SeededChoiceGenerator.order(4, rng)
			bins = Vector2i(colors[0], colors[1])
			var left: bool = rng.randi_range(0, 1) == 0
			item = bins.x if left else bins.y
			expected = Vector2i.LEFT if left else Vector2i.RIGHT
		_:
			return false
	ChallengePrompt.mount(self, key)
	resized.connect(queue_redraw)
	return true


func is_challenge_valid() -> bool:
	match _kind:
		&"sort_left_right":
			return expected == (Vector2i.LEFT if item < 4 else Vector2i.RIGHT)
		&"opposite_color_side":
			return bins.x != bins.y and expected == (Vector2i.LEFT if item == bins.x else Vector2i.RIGHT)
	return expected in SwipeDirection.DIRECTIONS


func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.55)
	var radius: float = minf(size.x, size.y) * 0.2
	if radius <= 0.0:
		return
	match _kind:
		&"follow_the_eyes":
			draw_circle(center, radius, FACE, true, -1.0, true)
			for side: float in [-1.0, 1.0]:
				var eye: Vector2 = center + Vector2(side * radius * 0.38, -radius * 0.15)
				draw_circle(eye, radius * 0.24, INK, true, -1.0, true)
				draw_circle(eye + Vector2(expected) * radius * 0.12, radius * 0.11, Color("#141521"), true, -1.0, true)
		&"sort_left_right":
			DirectionIndicator.draw_arrow(self, Vector2(size.x * 0.14, center.y), Vector2i.LEFT, radius * 0.6, ChoiceGrid.COLORS[0])
			DirectionIndicator.draw_arrow(self, Vector2(size.x * 0.86, center.y), Vector2i.RIGHT, radius * 0.6, ChoiceGrid.COLORS[1])
		&"opposite_color_side":
			for pair: Array in [[bins.x, size.x * 0.12], [bins.y, size.x * 0.88]]:
				var bin := Rect2(Vector2(float(pair[1]) - radius * 0.45, center.y - radius), Vector2(radius * 0.9, radius * 2.0))
				draw_rect(bin, ChoiceGrid.COLORS[pair[0]], false, 6.0)
				ProceduralShapeRenderer.draw_mark(self, pair[0], bin.get_center(), radius * 0.3, ChoiceGrid.COLORS[pair[0]])
			draw_circle(center, radius * 0.7, ChoiceGrid.COLORS[item], true, -1.0, true)
			ProceduralShapeRenderer.draw_mark(self, item, center, radius * 0.3, INK)


func submit_input(input: InputEvent) -> void:
	var direction: Vector2i = _recognizer.accept(input, self, context.active_elapsed_usec())
	if direction == Vector2i.ZERO:
		return
	record_evidence(SwipeDirection.DIRECTIONS.find(direction), 0)
	if direction == expected:
		note_reaction(_recognizer.accepted_start_usec)
		finish()
	else:
		fail(&"ROUND_WRONG_DIRECTION")


func set_suspended(suspended: bool) -> void:
	super(suspended)
	_recognizer.reset()


func cancel() -> void:
	super()
	_recognizer.reset()

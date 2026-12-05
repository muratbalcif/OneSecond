class_name SwipeDirection
extends BaseMiniGame

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIRECTION_KEYS: Array[String] = ["DIRECTION_UP", "DIRECTION_DOWN", "DIRECTION_LEFT", "DIRECTION_RIGHT"]

var shown_direction: Vector2i
var reverse: bool
var _recognizer := SwipeRecognizer.new()
var _caption: Label


func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	var index: int = rng.randi_range(0, DIRECTIONS.size() - 1)
	if competitive():
		index = int(context.challenge.get("expected", -1))
		if index < 0 or index >= DIRECTIONS.size():
			return false
	shown_direction = DIRECTIONS[index]
	reverse = context.definition.id == &"reverse_swipe" or (
		context.modifier != null and context.modifier.kind == ChallengeModifierDefinition.Kind.REVERSE_RULE)
	ChallengePrompt.mount(self, "SWIPE_OPPOSITE" if reverse else "SWIPE_DIRECTION")
	_caption = Label.new()
	_caption.text = DIRECTION_KEYS[index]
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_theme_font_size_override("font_size", ArenaPremiumTheme.game_font("instruction"))
	add_child(_caption)
	_caption.anchor_top = 0.76
	_caption.anchor_right = 1.0
	_caption.anchor_bottom = 0.94
	resized.connect(queue_redraw)
	return true


func is_challenge_valid() -> bool:
	return shown_direction in DIRECTIONS


func _draw() -> void:
	if shown_direction == Vector2i.ZERO:
		return
	var center := Vector2(size.x * 0.5, size.y * 0.49)
	var span: float = minf(size.x * 0.7, size.y * 0.5)
	if reverse:
		draw_arc(center, span * 0.49, 0.0, TAU, 48, Color("#79A9FF"), 6.0, true)
		span *= 0.72
	DirectionIndicator.draw_arrow(self, center, shown_direction, span, Color("#79A9FF") if reverse else Color("#79E8B0"))


func submit_input(input: InputEvent) -> void:
	var direction: Vector2i = _recognizer.accept(input, self, context.active_elapsed_usec())
	if direction == Vector2i.ZERO:
		return
	var expected: Vector2i = -shown_direction if reverse else shown_direction
	record_evidence(DIRECTIONS.find(direction), 0)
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

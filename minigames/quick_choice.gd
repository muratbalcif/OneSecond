class_name QuickChoice
extends ChoiceGrid

## Small one-tap decisions sharing the answer grid: numbers, true/false, shadows, change spotting, flash counting.

const FLASH_PERIOD_MS: int = 300
const FLASH_ON_MS: int = 160
const WIDE_KINDS: Array[StringName] = [&"even_odd", &"true_false", &"shadow_match", &"count_flashes"]

var labels: Array[String] = []
var shapes: Array[int] = []
var value: int
var target_shape: int = -1
var changed_shape: int = -1
var flashes: int
var _reference: Label
var _reference_rect: Rect2
var _preview_started_usec: int = -1


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	var key: String
	match _kind:
		&"biggest_number":
			key = "CHOOSE_BIGGEST_NUMBER"
			var high: int = 9 + context.difficulty * 10
			var values: Array[int] = []
			while values.size() < 4:
				var candidate: int = rng.randi_range(1, high)
				if candidate not in values:
					values.append(candidate)
			correct_index = values.find(values.max())
			for number: int in values:
				labels.append(str(number))
		&"even_odd":
			key = "EVEN_OR_ODD"
			value = rng.randi_range(1, 9 if context.difficulty < 4 else 99)
			labels.assign(["ANSWER_EVEN", "ANSWER_ODD"])
			correct_index = value % 2
		&"true_false":
			key = "TRUE_OR_FALSE"
			var high: int = 9 if context.difficulty < 5 else 49
			var left: int = rng.randi_range(1, high)
			var right: int = rng.randi_range(1, high - 1)
			if right >= left:
				right += 1
			var greater: bool = rng.randi_range(0, 1) == 0
			value = left - right
			labels.assign(["ANSWER_TRUE", "ANSWER_FALSE"])
			correct_index = 0 if (left > right) == greater else 1
			_mount_reference("%d %s %d" % [left, ">" if greater else "<", right])
		&"shadow_match":
			key = "MATCH_SHADOW"
			shapes = SeededChoiceGenerator.order(4, rng)
			correct_index = rng.randi_range(0, 3)
			target_shape = shapes[correct_index]
		&"which_changed":
			key = "FIND_CHANGED"
			for index: int in range(4):
				shapes.append(rng.randi_range(0, 3))
			correct_index = rng.randi_range(0, 3)
			changed_shape = (shapes[correct_index] + rng.randi_range(1, 3)) % 4
		&"count_flashes":
			key = "COUNT_FLASHES"
			flashes = rng.randi_range(1, 3 if context.difficulty < 5 else 4)
			labels.assign(["1", "2", "3", "4"])
			correct_index = flashes - 1
		_:
			return false
	if _kind == &"even_odd":
		_mount_reference(str(value))
	build_grid(key)
	return true


func _mount_reference(text: String) -> void:
	_reference = mount_reference(0.0, 0.0, ArenaPremiumTheme.game_font("expression"))
	_reference.name = "Expression"
	_reference.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_reference.text = text


func is_challenge_valid() -> bool:
	if correct_index < 0 or correct_index >= cells.size():
		return false
	match _kind:
		&"biggest_number":
			var numbers: Array[int] = []
			for label: String in labels:
				if int(label) in numbers:
					return false
				numbers.append(int(label))
			return numbers[correct_index] == numbers.max()
		&"even_odd":
			return correct_index == value % 2
		&"true_false":
			return value != 0
		&"shadow_match":
			return shapes.count(target_shape) == 1 and shapes[correct_index] == target_shape
		&"which_changed":
			return changed_shape in range(4) and changed_shape != shapes[correct_index]
		&"count_flashes":
			return flashes == correct_index + 1 and flashes * FLASH_PERIOD_MS <= context.definition.minimum_preview_ms
	return true


func begin_preview() -> void:
	if _kind == &"count_flashes":
		_preview_started_usec = Time.get_ticks_usec()
		set_process(true)


func start() -> void:
	super()
	set_process(false)
	_preview_started_usec = -1
	if _kind == &"which_changed":
		shapes[correct_index] = changed_shape
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


## shortcut: the flash animation runs on the wall clock during the preview, so pausing mid-preview does not freeze it;
## move it onto a pause-aware preview clock if players report missing flashes after resuming.
func lamp_lit() -> bool:
	if _preview_started_usec < 0:
		return false
	@warning_ignore("integer_division")
	var elapsed_ms: int = (Time.get_ticks_usec() - _preview_started_usec) / 1000
	return elapsed_ms < flashes * FLASH_PERIOD_MS and elapsed_ms % FLASH_PERIOD_MS < FLASH_ON_MS


## Wide layout: prompt, a reference band, then two answer columns.
func _wide() -> bool:
	return _kind in WIDE_KINDS


func _layout() -> void:
	if not _wide():
		super()
		return
	var gap: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_GAP)
	var prompt_height: float = ArenaPremiumTheme.px(64.0)
	var reference_height: float = ArenaPremiumTheme.px(150.0)
	var count: int = labels.size() if not labels.is_empty() else shapes.size()
	@warning_ignore("integer_division")
	var rows: int = (count + 1) / 2
	var answer_height: float = ArenaPremiumTheme.px(ArenaPremiumTheme.ANSWER_HEIGHT * ArenaPremiumTheme.game_scale)
	var block: float = prompt_height + reference_height + (answer_height + gap) * rows + gap * 2.0
	# Short arenas (16:9 phones under the HUD) shrink the whole block instead of clipping the answers.
	var fit: float = minf(1.0, size.y / block) if block > 0.0 else 1.0
	prompt_height *= fit
	reference_height *= fit
	answer_height *= fit
	gap *= fit
	block *= fit
	var top: float = maxf(0.0, (size.y - block) * 0.4)
	if is_instance_valid(_prompt):
		place_band(_prompt, top, prompt_height)
	_reference_rect = Rect2(Vector2(0.0, top + prompt_height + gap), Vector2(size.x, reference_height))
	if is_instance_valid(_reference):
		place_band(_reference, _reference_rect.position.y, reference_height)
	var answers_top: float = _reference_rect.end.y + gap
	cells.clear()
	var width: float = (size.x - gap) * 0.5
	for index: int in range(count):
		@warning_ignore("integer_division")
		cells.append(Rect2(Vector2((index % 2) * (width + gap), answers_top + (index / 2) * (answer_height + gap)),
			Vector2(width, answer_height)))
	queue_redraw()


func _draw() -> void:
	super()
	var center: Vector2 = _reference_rect.get_center()
	var radius: float = _reference_rect.size.y * 0.36
	if _kind == &"shadow_match":
		draw_card(Rect2(center - Vector2.ONE * radius * 1.3, Vector2.ONE * radius * 2.6))
		ProceduralShapeRenderer.draw_mark(self, target_shape, center, radius, Color("#05060B"))
	elif _kind == &"count_flashes":
		draw_circle(center, radius, COLORS[3] if lamp_lit() else SURFACE, true, -1.0, true)
		draw_circle(center, radius, ArenaPremiumTheme.BORDER, false, 4.0, true)


func draw_choice(index: int, cell: Rect2) -> void:
	if not shapes.is_empty():
		draw_card(cell)
		var color: Color = COLORS[index] if _kind == &"shadow_match" else COLORS[1]
		ProceduralShapeRenderer.draw_mark(self, shapes[index], cell.get_center(),
			minf(cell.size.x, cell.size.y) * 0.3, color)
	elif _kind == &"biggest_number":
		draw_card(cell)
		draw_label(labels[index], cell.get_center(), roundi(cell.size.x * 0.4))
	else:
		draw_answer(tr(labels[index]), cell)

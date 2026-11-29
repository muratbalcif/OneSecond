extends BaseMiniGame

const COLORS: Array[Color] = [Color("#FF647C"), Color("#79E8B0"), Color("#79A9FF"), Color("#FFDB68")]
const SYMBOLS: Array[String] = ["●", "■", "▲", "◆"]
const COLOR_KEYS: Array[String] = ["COLOR_RED", "COLOR_GREEN", "COLOR_BLUE", "COLOR_YELLOW"]
var _target: int
var _cells: Array[Rect2] = []
var _prompt: Label
var _kind: StringName
var _color: int

func prepare() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed_value
	_target = rng.randi_range(0, 3)
	_color = rng.randi_range(0, 3)
	_kind = context.definition.id
	_prompt = Label.new()
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 48)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_prompt)
	match _kind:
		&"color_choice":
			_prompt.text = tr("CHOOSE_COLOR") % tr(COLOR_KEYS[_target])
		&"largest_shape":
			_prompt.text = tr("CHOOSE_LARGEST")
		&"odd_shape":
			_prompt.text = tr("CHOOSE_ODD")
		_:
			return false
	resized.connect(_layout)
	_layout()
	return true

func _layout() -> void:
	_prompt.position = Vector2.ZERO
	_prompt.size = Vector2(size.x, size.y * 0.22)
	_cells.clear()
	var side: float = minf(size.x * 0.43, size.y * 0.34)
	for i: int in range(4):
		var center := Vector2(size.x * (0.25 if i % 2 == 0 else 0.75), size.y * (0.43 if i < 2 else 0.79))
		_cells.append(Rect2(center - Vector2.ONE * side / 2.0, Vector2.ONE * side))
	queue_redraw()

func _draw() -> void:
	for i: int in range(_cells.size()):
		var cell: Rect2 = _cells[i]
		var center: Vector2 = cell.get_center()
		var radius: float = cell.size.x * 0.32
		var color: Color = COLORS[_color]
		if _kind == &"color_choice":
			color = COLORS[i]
		elif _kind == &"largest_shape":
			radius *= 1.25 if i == _target else 0.55 + 0.08 * i
		if _kind == &"odd_shape" and i == _target:
			draw_rect(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), color)
		else:
			draw_circle(center, radius, color)
		if _kind == &"color_choice":
			var font: Font = ThemeDB.fallback_font
			var label: String = tr(COLOR_KEYS[i])
			var font_size: int = maxi(16, int(cell.size.x * 0.10))
			var width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, center + Vector2(-width / 2.0, radius + font_size), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)

func submit_input(input: InputEvent) -> void:
	var point: Vector2
	if input is InputEventScreenTouch and input.pressed:
		point = input.position
	elif input is InputEventMouseButton and input.pressed and input.button_index == MOUSE_BUTTON_LEFT:
		point = input.position
	else:
		return
	var local_point: Vector2 = get_global_transform_with_canvas().affine_inverse() * point
	for i: int in range(_cells.size()):
		if _cells[i].has_point(local_point):
			if i == _target:
				finish()
			else:
				fail(&"ROUND_WRONG_CHOICE")
			return

class_name LeaderboardSegmentedControl
extends PanelContainer

signal selected(value: String)

var _row: HBoxContainer
var _values: Array[String] = []
var _labels: Dictionary = {}
var _icons: Dictionary = {}
var _buttons: Dictionary = {}
var _picked: String = ""
var _height: int = ArenaDesignTokens.SCOPE_SELECTOR_HEIGHT
var _emphasis: bool = true


func _ready() -> void:
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SURFACE, ArenaDesignTokens.BORDER, ArenaDesignTokens.FILTER_RADIUS, 8))
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	add_child(_row)


func configure(values: Array[String], labels: Dictionary, icons: Dictionary, picked: String,
		height: int, emphasis: bool = true) -> void:
	_values = values.duplicate()
	_labels = labels.duplicate()
	_icons = icons.duplicate()
	_picked = picked
	_height = height
	_emphasis = emphasis
	custom_minimum_size.y = height
	_rebuild()


func set_picked(value: String) -> void:
	_picked = value
	_paint()


func _rebuild() -> void:
	for child: Node in _row.get_children():
		child.queue_free()
	_buttons.clear()
	for value: String in _values:
		var button := Button.new()
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = maxi(64, _height - 16)
		button.text = str(_labels.get(value, value))
		button.clip_text = true
		button.add_theme_font_size_override("font_size", ArenaDesignTokens.FILTER_TEXT)
		var icon_id: Variant = _icons.get(value, &"")
		if icon_id is StringName and not str(icon_id).is_empty():
			button.icon = ArcadeIcons.texture(icon_id)
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", 36)
			button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.pressed.connect(_on_pressed.bind(value))
		_row.add_child(button)
		_buttons[value] = button
	_paint()


func _on_pressed(value: String) -> void:
	if value == _picked:
		_paint()
		return
	_picked = value
	_paint()
	selected.emit(value)


func _paint() -> void:
	for value: String in _buttons:
		var button: Button = _buttons[value]
		var on: bool = value == _picked
		button.set_pressed_no_signal(on)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
			var fill := StyleBoxFlat.new()
			if on:
				if _emphasis:
					fill.bg_color = ArenaDesignTokens.PRIMARY
					fill.border_color = ArenaDesignTokens.PRIMARY
				else:
					fill.bg_color = ArenaDesignTokens.SELECTED_BACKGROUND
					fill.border_color = ArenaDesignTokens.PRIMARY
					fill.set_border_width_all(ArenaDesignTokens.BORDER_WIDTH)
			else:
				fill.bg_color = ArenaDesignTokens.SURFACE_ELEVATED if state == &"hover" \
					else ArenaDesignTokens.SURFACE
				fill.border_color = Color(0, 0, 0, 0)
			fill.set_corner_radius_all(ArenaDesignTokens.RADIUS_MD)
			fill.set_content_margin_all(12)
			button.add_theme_stylebox_override(state, fill)
		var ink: Color = ArenaDesignTokens.TEXT_ON_PRIMARY if on and _emphasis \
			else (ArenaDesignTokens.SELECTED_TEXT if on else ArenaDesignTokens.TEXT_SECONDARY)
		for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed", "_disabled"]:
			button.add_theme_color_override("font%s_color" % state, ink)
		button.modulate = Color.WHITE

class_name DurationSelector
extends HBoxContainer

signal duration_changed(duration_ms: int)
signal duration_selected(duration_ms: int)

const DESCRIPTIONS: Array[StringName] = [
	&"DIFFICULTY_EXTREME", &"DIFFICULTY_HARD", &"DIFFICULTY_NORMAL",
	&"DIFFICULTY_RELAXED", &"DIFFICULTY_EASY",
]

var selected_ms: int = 1000:
	set(value):
		selected_ms = RoundDuration.normalize(value)
		if is_node_ready():
			_refresh()
var _buttons: Dictionary[int, Button] = {}
var _captions: Dictionary[int, Label] = {}


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var group := ButtonGroup.new()
	for index: int in range(RoundDuration.VALUES.size()):
		var duration_ms: int = RoundDuration.VALUES[index]
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		add_child(column)

		var option := Button.new()
		option.theme_type_variation = &"DurationButton"
		option.text = RoundDuration.label_key(duration_ms)
		option.custom_minimum_size = Vector2(DesignTokens.TOUCH, DesignTokens.TOUCH)
		option.add_theme_font_size_override("font_size", DesignTokens.BODY)
		option.add_theme_constant_override("icon_max_width", 26)
		option.toggle_mode = true
		option.button_group = group
		option.pressed.connect(_select.bind(duration_ms))
		_buttons[duration_ms] = option
		column.add_child(option)

		var caption := Label.new()
		caption.text = DESCRIPTIONS[index]
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
		_captions[duration_ms] = caption
		column.add_child(caption)
	for index: int in range(RoundDuration.VALUES.size()):
		var option: Button = _buttons[RoundDuration.VALUES[index]]
		if index > 0:
			option.focus_neighbor_left = option.get_path_to(_buttons[RoundDuration.VALUES[index - 1]])
		if index + 1 < RoundDuration.VALUES.size():
			option.focus_neighbor_right = option.get_path_to(_buttons[RoundDuration.VALUES[index + 1]])
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _select(duration_ms: int) -> void:
	selected_ms = duration_ms
	duration_changed.emit(duration_ms)
	duration_selected.emit(duration_ms)


func _refresh() -> void:
	for duration_ms: int in _buttons:
		var option: Button = _buttons[duration_ms]
		var selected: bool = duration_ms == selected_ms
		option.set_pressed_no_signal(selected)
		option.icon = ArcadeIcons.texture(&"check") if selected else null
		var index: int = RoundDuration.VALUES.find(duration_ms)
		option.tooltip_text = tr("DURATION_CHOICE_FORMAT") % [
			tr(RoundDuration.label_key(duration_ms)), tr(DESCRIPTIONS[index]),
		]
		_captions[duration_ms].add_theme_color_override("font_color",
			DesignTokens.PRIMARY if selected else DesignTokens.TEXT_SECONDARY)

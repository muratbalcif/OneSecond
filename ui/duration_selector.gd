class_name DurationSelector
extends HBoxContainer

signal duration_selected(duration_ms: int)

const DESCRIPTIONS: Array[StringName] = [
	&"DIFFICULTY_EXTREME", &"DIFFICULTY_HARD", &"DIFFICULTY_NORMAL",
	&"DIFFICULTY_RELAXED", &"DIFFICULTY_EASY",
]

var selected_ms: int = 1000
var _buttons: Dictionary[int, Button] = {}


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var group := ButtonGroup.new()
	for index: int in range(RoundDuration.VALUES.size()):
		var duration_ms: int = RoundDuration.VALUES[index]
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		add_child(column)

		var option := Button.new()
		option.text = RoundDuration.label_key(duration_ms)
		option.custom_minimum_size.y = 116
		option.add_theme_font_size_override("font_size", 40)
		option.toggle_mode = true
		option.button_group = group
		option.pressed.connect(_select.bind(duration_ms))
		_buttons[duration_ms] = option
		column.add_child(option)

		var caption := Label.new()
		caption.text = DESCRIPTIONS[index]
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 30)
		column.add_child(caption)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _select(duration_ms: int) -> void:
	selected_ms = duration_ms
	_refresh()
	duration_selected.emit(duration_ms)


func _refresh() -> void:
	selected_ms = RoundDuration.normalize(selected_ms)
	for duration_ms: int in _buttons:
		var option: Button = _buttons[duration_ms]
		option.set_pressed_no_signal(duration_ms == selected_ms)
		var index: int = RoundDuration.VALUES.find(duration_ms)
		option.tooltip_text = tr("DURATION_CHOICE_FORMAT") % [
			tr(RoundDuration.label_key(duration_ms)), tr(DESCRIPTIONS[index]),
		]

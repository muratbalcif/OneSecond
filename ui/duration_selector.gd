class_name DurationSelector
extends HBoxContainer

signal duration_changed(duration_ms: int)
signal duration_selected(duration_ms: int)

var selected_ms: int = 1000:
	set(value):
		selected_ms = RoundDuration.normalize(value)
		if is_node_ready():
			_refresh()
var _buttons: Dictionary[int, Button] = {}


func _ready() -> void:
	name = "DurationSelector"
	add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for index: int in range(RoundDuration.VALUES.size()):
		var duration_ms: int = RoundDuration.VALUES[index]
		var option := Button.new()
		option.theme_type_variation = &"DurationButton"
		option.text = RoundDuration.label_key(duration_ms)
		option.custom_minimum_size = Vector2(0, DesignTokens.TOUCH)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.add_theme_font_size_override("font_size", DesignTokens.BODY)
		option.add_theme_constant_override("icon_max_width", 26)
		option.toggle_mode = true
		option.button_group = group
		option.pressed.connect(_select.bind(duration_ms))
		_buttons[duration_ms] = option
		option.toggle_mode = true
		add_child(option)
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
		option.tooltip_text = tr("ROUND_DURATION") % tr(RoundDuration.label_key(duration_ms))

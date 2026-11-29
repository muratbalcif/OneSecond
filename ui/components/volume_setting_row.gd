class_name VolumeSettingRow
extends VBoxContainer

signal adjusted(gain: float, persist_value: bool)

var title_key: String
var gain: float
var _slider: HSlider
var _value: Label
var _dragging: bool
var _drag_dirty: bool


func configure(title: String, initial_gain: float) -> void:
	title_key = title
	gain = initial_gain


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)

	var title := Label.new()
	title.text = title_key
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", DesignTokens.BODY)
	header.add_child(title)

	_value = Label.new()
	_value.add_theme_color_override("font_color", DesignTokens.ACCENT)
	_value.add_theme_font_size_override("font_size", DesignTokens.BODY)
	header.add_child(_value)
	ArcadeTypography.use_tabular(_value)

	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.01
	_slider.value = gain
	_slider.scrollable = false
	_slider.custom_minimum_size.y = DesignTokens.TOUCH
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.value_changed.connect(_on_value_changed)
	_slider.drag_started.connect(_on_drag_started)
	_slider.drag_ended.connect(_on_drag_ended)
	add_child(_slider)
	_refresh_text()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_text()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_commit_drag()


func _exit_tree() -> void:
	_commit_drag()


func _refresh_text() -> void:
	if not is_instance_valid(_slider) or not is_instance_valid(_value):
		return
	_slider.accessibility_name = tr(title_key)
	_value.text = tr("VOLUME_PERCENT") % roundi(gain * 100.0)


func _on_value_changed(next_gain: float) -> void:
	gain = next_gain
	_drag_dirty = _dragging
	_refresh_text()
	adjusted.emit(gain, not _dragging)


func _on_drag_started() -> void:
	_dragging = true


func _on_drag_ended(_changed: bool) -> void:
	_commit_drag()


func _commit_drag() -> void:
	_dragging = false
	if _drag_dirty:
		_drag_dirty = false
		adjusted.emit(gain, true)

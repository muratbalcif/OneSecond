class_name AuthProgressDialog
extends CanvasLayer

## Modal progress dialog for sign-in / account creation. Blocks input (no double submits) until hidden.

var _label: Label
var _spinner: Control
var _angle: float = 0.0


func _ready() -> void:
	layer = 60
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 0)
	card.add_theme_stylebox_override("panel", AuthWidgets.panel(AuthWidgets.SURFACE, AuthWidgets.BORDER, AuthWidgets.RADIUS, 48))
	center.add_child(card)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 32)
	card.add_child(column)
	_spinner = Control.new()
	_spinner.custom_minimum_size = Vector2(120, 120)
	_spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spinner.draw.connect(_draw_spinner)
	column.add_child(_spinner)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", AuthWidgets.BUTTON_SIZE)
	_label.add_theme_color_override("font_color", AuthWidgets.TEXT)
	column.add_child(_label)
	hide_progress()


func show_progress(message_key: String) -> void:
	_label.text = message_key
	_angle = 0.0
	visible = true
	set_process(true)


func hide_progress() -> void:
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	_angle = fmod(_angle + delta * TAU * 1.2, TAU)
	_spinner.queue_redraw()


func _draw_spinner() -> void:
	var center: Vector2 = _spinner.size * 0.5
	var radius: float = minf(center.x, center.y) - 8.0
	_spinner.draw_arc(center, radius, 0.0, TAU, 48, Color(AuthWidgets.MINT, 0.18), 10.0, true)
	_spinner.draw_arc(center, radius, _angle, _angle + TAU * 0.3, 24, AuthWidgets.MINT, 10.0, true)

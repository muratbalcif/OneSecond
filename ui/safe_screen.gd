class_name SafeScreen
extends Control

const INSET: int = 72

var content: VBoxContainer
var _margin: MarginContainer


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("#141521")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_margin = MarginContainer.new()
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content = VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(content)
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_margin):
		_update_insets.call_deferred()


func _update_insets() -> void:
	var safe: Rect2 = get_viewport_rect()
	if OS.has_feature("mobile"):
		var physical: Rect2i = DisplayServer.get_display_safe_area()
		if physical.has_area():
			safe = get_viewport().get_screen_transform().affine_inverse() * Rect2(physical)
	var bounds: Rect2 = get_viewport_rect()
	_margin.add_theme_constant_override("margin_left", INSET + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_top", INSET + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_right", INSET + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_bottom", INSET + ceili(maxf(0, bounds.end.y - safe.end.y)))


func spacer() -> void:
	var item := Control.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(item)


func label(message: String, font_size: int = 46, color: Color = Color("#F4F5FA")) -> Label:
	var item := Label.new()
	item.text = message
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	content.add_child(item)
	return item


func button(message: String, action: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = message
	item.custom_minimum_size.y = 132
	item.pressed.connect(action)
	if primary:
		item.theme_type_variation = &"PrimaryButton"
	content.add_child(item)
	return item

class_name SettingsDialog
extends Control

## Premium modal sheet over a dimmed screen: option pickers (language, round duration, effects) and
## confirmations. Tapping the dim area or Cancel closes it; the owner closes it on Back.

signal closed

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var body: VBoxContainer
var card: GradientCard


func _init(title_key: String = "") -> void:
	name = "SettingsDialog"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.03, 0.08, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = GradientCard.new(T.settings_hero(), Vector4(16, 14, 16, 14))
	card.name = "Sheet"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(card)
	body = VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(body)
	var title := T.label(self, title_key, 19, T.TEXT)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(title)
	resized.connect(_fit)


func _ready() -> void:
	(body.get_node("Title") as Label).add_theme_font_override("font", T.font(self, 1.0))
	_fit()
	if not T.reduced_motion():
		card.modulate.a = 0.0
		card.create_tween().tween_property(card, "modulate:a", 1.0, 0.16)


func _fit() -> void:
	card.custom_minimum_size.x = minf(size.x - T.px(32), T.px(360))


func message(text: String, color: Color = T.TEXT_SECONDARY, translate: bool = true) -> Label:
	var label := T.label(self, text, 13.5, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT if translate else Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(label)
	return label


## One row per option; the current one shows a check. `pick` receives the option value.
func options(choices: Array, current: Variant, pick: Callable) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 0)
	body.add_child(section)
	for choice: Array in choices:
		var row := SettingsRow.new("check_badge" if choice[1] == current else "", choice[0], SettingsRow.Kind.ACTION)
		row.name = "Option_" + str(choice[1])
		if choice[1] == current:
			row.title_label.add_theme_color_override("font_color", T.SUCCESS)
		row.pressed.connect(func() -> void:
			close()
			pick.call(choice[1]))
		section.add_child(row)
	button("OS10_CANCEL", false, close)


func button(key: String, primary: bool, run: Callable, danger: bool = false) -> NeonButton:
	var item := NeonButton.new(key, T.danger_button() if danger else (T.purple_button() if primary else {
		"fill_a": Color("#1A1F3D"), "fill_b": Color("#161A36"), "border_a": Color("#5A63A8"),
		"border_b": Color("#3D4385"), "glow_size": 0.0, "top_highlight": 0.0}), 44)
	item.name = "Button_" + key.to_lower()
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.pressed.connect(run)
	body.add_child(item)
	return item


func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()

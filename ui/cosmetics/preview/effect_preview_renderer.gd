class_name EffectPreviewRenderer
extends Control

## Plays the pack through the real gameplay FeedbackPlayer (via its preview_pack hook),
## so the shop shows exactly what a round shows without touching the equipped loadout.

const PREVIEW_EVENTS: Array[StringName] = [&"round_success", &"target_hit", &"combo_milestone", &"new_record", &"level_up"]

var pack: EffectPackDefinition
var feedback: FeedbackPlayer
var _hint: Label


func configure(definition: EffectPackDefinition) -> void:
	pack = definition
	custom_minimum_size = Vector2(0, 480)
	clip_contents = true
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	feedback = FeedbackPlayer.new()
	feedback.preview_pack = pack
	feedback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(feedback)
	_hint = Label.new()
	_hint.text = tr("SHOP_TAP_TO_PREVIEW")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -48
	_hint.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	_hint.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	mouse_filter = Control.MOUSE_FILTER_STOP
	call_deferred("replay")


func preview_event() -> StringName:
	if pack == null:
		return &""
	for event: StringName in PREVIEW_EVENTS:
		if pack.supported_events.has(String(event)):
			return event
	return &""


func replay() -> void:
	var event: StringName = preview_event()
	if event.is_empty() or not is_instance_valid(feedback):
		return
	feedback.cancel()
	feedback.display(event, size * 0.5 if size.x > 1.0 else Vector2.INF, false, 3)


func cleanup() -> void:
	if is_instance_valid(feedback):
		feedback.cancel()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		replay()
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ShopDesign.BACKGROUND, true)
	draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), ShopDesign.SURFACE, false, 2.0)

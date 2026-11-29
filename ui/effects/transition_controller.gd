class_name TransitionController
extends RefCounted

const OVERLAY: StringName = &"os07_screen_transition"
const MOTION: StringName = &"os07_transition_motion"
const ENTER_SECONDS: float = 0.13


static func enter(screen: Control, reduced: bool, allow_content_motion: bool = true) -> void:
	cancel(screen)
	if reduced or not screen.is_inside_tree():
		return
	var shade := ColorRect.new()
	shade.color = Color(DesignTokens.BACKGROUND, 0.24)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.focus_mode = Control.FOCUS_NONE
	shade.z_index = 20
	screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.set_meta(OVERLAY, shade)

	var motion: Tween = shade.create_tween()
	shade.set_meta(MOTION, motion)
	motion.set_parallel()
	motion.tween_property(shade, "modulate:a", 0.0, ENTER_SECONDS).set_trans(Tween.TRANS_QUAD)
	if allow_content_motion:
		var accent := ColorRect.new()
		accent.color = Color(DesignTokens.ACCENT, 0.42)
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent.size = Vector2(128, 3)
		accent.position = Vector2(screen.size.x * 0.5 - 82.0, 4.0)
		accent.pivot_offset = accent.size * 0.5
		shade.add_child(accent)
		motion.tween_property(accent, "position:x", screen.size.x * 0.5 - 64.0, ENTER_SECONDS)
		motion.tween_property(accent, "scale:x", 1.15, ENTER_SECONDS)
	motion.chain().tween_callback(_finish.bind(screen, shade))


static func _finish(screen: Control, shade: Control) -> void:
	if screen.has_meta(OVERLAY) and screen.get_meta(OVERLAY) == shade:
		screen.remove_meta(OVERLAY)
	shade.remove_meta(MOTION)
	shade.queue_free()


static func cancel(screen: Control) -> void:
	if not screen.has_meta(OVERLAY):
		return
	var shade: Variant = screen.get_meta(OVERLAY)
	screen.remove_meta(OVERLAY)
	if not is_instance_valid(shade):
		return
	var motion := shade.get_meta(MOTION) as Tween
	if motion != null:
		motion.kill()
	shade.remove_meta(MOTION)
	shade.free()

class_name ButtonFeedback
extends RefCounted

const ATTACHED: StringName = &"os07_button_feedback"

class Pulse extends Control:
	const PRESS_SECONDS: float = 0.06
	const RELEASE_SECONDS: float = 0.10

	var button: BaseButton
	var on_activation: Callable
	var reduced_motion: Callable
	var motion: Tween
	var intensity: float:
		set(value):
			intensity = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.button_down.connect(_press)
		button.button_up.connect(_release)
		button.pressed.connect(_activate)

	func _press() -> void:
		if button.disabled:
			return
		_animate(1.0, PRESS_SECONDS)

	func _release() -> void:
		_animate(0.0, RELEASE_SECONDS)

	func _activate() -> void:
		if not button.disabled and on_activation.is_valid():
			on_activation.call()

	func cancel() -> void:
		if motion != null:
			motion.kill()
			motion = null
		intensity = 0.0

	func _animate(target: float, duration: float) -> void:
		if motion != null:
			motion.kill()
			motion = null
		if reduced_motion.is_valid() and reduced_motion.call():
			intensity = 0.0
			return
		motion = create_tween()
		motion.tween_property(self, "intensity", target, duration).set_trans(Tween.TRANS_QUAD)

	func _draw() -> void:
		if intensity <= 0.0:
			return
		var inner_size: Vector2 = size * lerpf(0.99, 0.96, intensity)
		var inner := Rect2((size - inner_size) * 0.5, inner_size)
		draw_rect(inner, Color(DesignTokens.TEXT_PRIMARY, intensity * 0.20), false, 3.0)


static func attach_tree(root: Node, activated: Callable = Callable(), prefers_reduced_motion: Callable = Callable()) -> void:
	for child: Node in root.get_children():
		attach_tree(child, activated, prefers_reduced_motion)
	var button := root as BaseButton
	if button == null or button.has_meta(ATTACHED):
		return
	button.set_meta(ATTACHED, true)
	var pulse := Pulse.new()
	pulse.button = button
	pulse.on_activation = activated
	pulse.reduced_motion = prefers_reduced_motion
	button.add_child(pulse)



static func cancel_tree(root: Node) -> void:
	if root is Pulse:
		root.cancel()
		return
	for child: Node in root.get_children():
		cancel_tree(child)

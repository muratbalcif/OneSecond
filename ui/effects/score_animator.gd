class_name ScoreAnimator
extends RefCounted

const RISE_SECONDS: float = 0.055
const RETURN_SECONDS: float = 0.105

var _label: Label
var _motion: Tween


func attach(label: Label) -> void:
	cancel()
	_label = label


func show_score(score: int, reduced: bool = false) -> void:
	if not is_instance_valid(_label):
		return
	cancel()
	_label.text = str(score)
	if reduced or not _label.is_inside_tree():
		return
	_label.pivot_offset = Vector2(_label.size.x * 0.08, _label.size.y * 0.5)
	_motion = _label.create_tween()
	_motion.tween_property(_label, "scale", Vector2.ONE * 1.08, RISE_SECONDS).set_trans(Tween.TRANS_QUAD)
	_motion.tween_property(_label, "scale", Vector2.ONE, RETURN_SECONDS).set_trans(Tween.TRANS_QUAD)


func cancel() -> void:
	if _motion != null:
		_motion.kill()
		_motion = null
	if is_instance_valid(_label):
		_label.scale = Vector2.ONE

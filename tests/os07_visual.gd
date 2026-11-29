extends RefCounted


func run(runner: Node, check: Callable) -> void:
	var host := Control.new()
	host.size = Vector2(936, 1200)
	runner.add_child(host)
	var player := FeedbackPlayer.new()
	host.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bounded: bool = true
	for index: int in range(200):
		player.display(&"target_hit", Vector2(260, 450))
		player.display(&"new_record", Vector2.INF, false, index % 5)
		bounded = bounded and player.effect_count() <= FeedbackPlayer.MAX_EFFECTS \
			and player.particle_count() <= FeedbackPlayer.MAX_PARTICLES and player.get_child_count() == 0
		player.advance_visual(0.012)
	check.call(bounded and player.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"visual pool is bounded with no input-intercepting child nodes")
	player.cancel()
	check.call(player.effect_count() == 0 and not player.is_processing(), "visual cancellation immediately empties the pool")
	player.display(&"round_failure", Vector2(120, 600), true)
	check.call(player.effect_count() == 1 and player.particle_count() == 0,
		"reduced motion keeps static failure feedback with zero particles")
	player.advance_visual(1.0)
	check.call(player.effect_count() == 0 and not player.is_processing(), "finished visual slots retire without callbacks")
	var label := Label.new()
	host.add_child(label)
	var score := ScoreAnimator.new()
	score.attach(label)
	score.show_score(4)
	score.show_score(10, true)
	check.call(label.text == "10" and label.scale == Vector2.ONE, "scores update immediately and cancellation restores scale")
	var button := Button.new()
	host.add_child(button)
	button.size = Vector2(260, 145)
	var bounds: Rect2 = button.get_rect()
	var activations: Array[int] = []
	ButtonFeedback.attach_tree(host, func() -> void: activations.append(1))
	ButtonFeedback.attach_tree(host, func() -> void: activations.append(1))
	button.button_down.emit()
	button.pressed.emit()
	button.button_up.emit()
	check.call(button.get_rect() == bounds and button.scale == Vector2.ONE and activations.size() == 1,
		"button presentation preserves touch geometry and adds no duplicate action")
	button.disabled = true
	button.pressed.emit()
	check.call(activations.size() == 1, "disabled buttons send no activation feedback")
	ButtonFeedback.cancel_tree(host)
	check.call(button.scale == Vector2.ONE, "cancelling button motion preserves its native transform")
	TransitionController.enter(host, false)
	TransitionController.enter(host, false)
	TransitionController.cancel(host)
	check.call(button.get_rect() == bounds and host.get_child_count() == 3,
		"screen transition replacement and cancellation release their presentation overlay")
	TransitionController.enter(host, true)
	check.call(host.get_child_count() == 3, "reduced motion uses an instant transition")
	TransitionController.enter(host, false)
	host.free()

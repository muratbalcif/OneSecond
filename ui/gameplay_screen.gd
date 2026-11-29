extends SafeScreen

@export var rules: GameRules

var controller: GameController
var score_label: Label
var status_label: Label
var meter: ProgressBar
var pause_button: Button
var _menu_button: Button
var _host: Control


func _ready() -> void:
	super()
	score_label = label("", 56)
	meter = ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size.y = 24
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(meter)
	status_label = label("", 60)
	_host = Control.new()
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_host)
	pause_button = button("ACTION_PAUSE", _toggle_pause)
	var pause_actions := CenterContainer.new()
	pause_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(pause_actions)
	pause_actions.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_button = button("ACTION_MENU", SceneRouter.menu)
	_menu_button.reparent(pause_actions, false)
	_menu_button.custom_minimum_size.x = 520
	_menu_button.hide()

	controller = GameController.new()
	add_child(controller)
	controller.changed.connect(_refresh)
	controller.round_scored.connect(_record_score)
	controller.finished.connect(_finish)
	controller.set_foreground(AppState.foreground)
	AppState.foreground_changed.connect(controller.set_foreground)
	controller.begin(rules, _host, randi(), not SettingsService.one_handed)


func _process(_delta: float) -> void:
	if controller.session.phase == GameState.Phase.PLAYING:
		meter.value = controller.round.timer.remaining_ms()


func _input(event: InputEvent) -> void:
	if controller == null or not AppState.foreground:
		return
	if event.is_action_pressed("ui_cancel"):
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return

	var phase: GameState.Phase = controller.session.phase
	if phase != GameState.Phase.PLAYING and phase != GameState.Phase.COUNTDOWN:
		return
	if event is InputEventKey:
		var definition: MiniGameDefinition = controller.round.mini_game.context.definition
		var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		var desktop_multitouch: bool = not OS.has_feature("mobile") \
			and definition.input_type == MiniGameDefinition.InputType.MULTITOUCH \
			and key in [KEY_A, KEY_L]
		if desktop_multitouch or (definition.id == &"tap_target" and key == KEY_SPACE) or (
				definition.input_type == MiniGameDefinition.InputType.SWIPE
				and key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]):
			controller.submit_input(event)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		var input_type: MiniGameDefinition.InputType = controller.round.mini_game.context.definition.input_type
		if input_type == MiniGameDefinition.InputType.DRAG or (
				input_type == MiniGameDefinition.InputType.MULTITOUCH and event is InputEventScreenDrag):
			controller.submit_input(event)
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		# Releases reach the recognizer even over UI so an owned gesture is discarded.
		var inside: bool = Rect2(Vector2.ZERO, _host.size).has_point(TouchTarget.local_point(_host, event.position))
		if inside or not event.pressed:
			controller.submit_input(event)


func _toggle_pause() -> void:
	if controller.session.phase == GameState.Phase.PAUSED:
		controller.resume_round()
	else:
		controller.pause_round()


func _refresh() -> void:
	var phase: GameState.Phase = controller.session.phase
	score_label.text = tr("SCORE_FORMAT") % controller.scoring.score
	status_label.remove_theme_color_override("font_color")
	pause_button.disabled = phase not in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING, GameState.Phase.PAUSED]
	pause_button.text = "ACTION_RESUME" if phase == GameState.Phase.PAUSED else "ACTION_PAUSE"
	_menu_button.visible = phase == GameState.Phase.PAUSED
	match phase:
		GameState.Phase.COUNTDOWN:
			status_label.text = "ROUND_READY"
			meter.max_value = controller.round.mini_game.context.definition.time_limit_ms
			meter.value = meter.max_value
		GameState.Phase.PLAYING:
			status_label.text = "ROUND_GO"
		GameState.Phase.ROUND_SUCCESS:
			status_label.text = "ROUND_SUCCESS"
			status_label.add_theme_color_override("font_color", Color("#79E8B0"))
		GameState.Phase.ROUND_FAILED:
			status_label.text = controller.reason
			status_label.add_theme_color_override("font_color", Color("#FF647C"))
			meter.value = 0
		GameState.Phase.PAUSED:
			status_label.text = "ROUND_PAUSED"
	if is_instance_valid(controller.round.mini_game):
		controller.round.mini_game.visible = phase != GameState.Phase.PAUSED


func _record_score(score: int) -> void:
	SaveService.record_score(score)
	HapticService.pulse()


func _finish(score: int, reason: StringName) -> void:
	SceneRouter.game_over(score, reason)

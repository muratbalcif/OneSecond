extends SafeScreen

@export var rules: GameRules

var run_configuration: RunConfiguration

var controller: GameController
var score_label: Label
var status_label: Label
var meter: ProgressBar
var pause_button: Button
var _menu_button: Button
var _host: Control
var _round_details: Label
var _shown_tenths: int = -1


func _ready() -> void:
	super()
	score_label = label("", 56)
	_round_details = label("", 34, Color("#79A9FF"))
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
	_menu_button = button("ACTION_MENU", _leave_run)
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
	if run_configuration == null:
		run_configuration = RunConfiguration.new(
			SaveService.store.round_duration_ms,
			not SettingsService.one_handed,
			SettingsService.adaptive_practice,
		)
	controller.performance.restore_profiles(SaveService.store.local_performance)
	controller.begin(rules, _host, randi(), run_configuration.allow_multitouch, run_configuration)


func _process(_delta: float) -> void:
	if controller.session.phase == GameState.Phase.PLAYING:
		var remaining: int = controller.round.timer.remaining_ms()
		meter.value = remaining
		_update_round_details(remaining)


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
			if controller.round.mini_game.context.modifier != null:
				status_label.text = "%s  ·  %s" % [tr("ROUND_READY"), tr("CHALLENGE_COMBINATION")]
			meter.max_value = controller.round.mini_game.context.duration_ms
			meter.value = meter.max_value
			_update_round_details(controller.round.mini_game.context.duration_ms, true)
		GameState.Phase.PLAYING:
			status_label.text = "ROUND_GO"
		GameState.Phase.ROUND_SUCCESS:
			status_label.text = String(controller.combo.key) if not controller.combo.key.is_empty() else "ROUND_SUCCESS"
			status_label.add_theme_color_override("font_color", Color("#79E8B0"))
		GameState.Phase.ROUND_FAILED:
			status_label.text = controller.reason
			status_label.add_theme_color_override("font_color", Color("#FF647C"))
			meter.value = 0
			_update_round_details(0)
		GameState.Phase.PAUSED:
			status_label.text = "ROUND_PAUSED"
	if is_instance_valid(controller.round.mini_game):
		controller.round.mini_game.visible = phase != GameState.Phase.PAUSED


@warning_ignore("integer_division")
func _update_round_details(remaining_ms: int, force: bool = false) -> void:
	var tenths: int = (remaining_ms + 99) / 100
	if tenths == _shown_tenths and not force:
		return
	_shown_tenths = tenths
	var duration_label: String = tr(RoundDuration.label_key(controller.configuration.duration_ms))
	var remaining: String = tr("REMAINING_TIME") % [tenths / 10, tenths % 10]
	_round_details.text = "%s  ·  %s  ·  %s" % [
		tr("ROUND_DURATION") % duration_label,
		tr("CURRENT_LEVEL") % controller.current_difficulty,
		remaining,
	]


func _record_score(score: int) -> void:
	if not controller.configuration.personalized:
		SaveService.record_score(score, controller.configuration.duration_ms)
	HapticService.pulse()


func _persist_performance() -> void:
	SaveService.store.local_performance = controller.performance.export_profiles()
	SaveService.persist()


func _finish(score: int, reason: StringName) -> void:
	_persist_performance()
	var snapshot: RunConfigurationSnapshot = controller.configuration
	var restart_config := RunConfiguration.new(snapshot.duration_ms, snapshot.allow_multitouch,
		snapshot.personalized, snapshot.allow_color_only)
	SceneRouter.game_over(score, reason, restart_config, controller.performance.summary())


func _leave_run() -> void:
	_persist_performance()
	SceneRouter.menu()

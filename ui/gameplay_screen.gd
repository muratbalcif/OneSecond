extends SafeScreen

@export var rules: GameRules

var run_configuration: RunConfiguration

var controller: GameController
var score_label: Label
var status_label: Label
var meter: ProgressBar
var pause_button: Button
var pause_overlay: PauseOverlay
var _host: Control
var _arena_surface: ArenaSurface
var _level_badge: Label
var _duration_label: Label
var _time_label: Label
var _shown_tenths: int = -1
var _previous_best: int = -1
var _leaving: bool = false


func _ready() -> void:
	super()
	content.add_theme_constant_override("separation", 16)

	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 24)
	navigation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(navigation)
	var badge := PanelContainer.new()
	badge.theme_type_variation = &"StatCard"
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	navigation.add_child(badge)
	_level_badge = _hud_label(badge, "", DesignTokens.BODY, DesignTokens.ACCENT)
	var navigation_space := Control.new()
	navigation_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	navigation_space.size_flags_horizontal = SIZE_EXPAND_FILL
	navigation.add_child(navigation_space)
	pause_button = Button.new()
	pause_button.text = "ACTION_PAUSE"
	pause_button.icon = ArcadeIcons.texture(&"pause")
	pause_button.expand_icon = true
	pause_button.add_theme_constant_override("icon_max_width", 36)
	pause_button.add_theme_font_size_override("font_size", DesignTokens.BODY)
	pause_button.custom_minimum_size.y = DesignTokens.TOUCH
	pause_button.pressed.connect(_toggle_pause)
	navigation.add_child(pause_button)

	var scoreboard := HBoxContainer.new()
	scoreboard.add_theme_constant_override("separation", 24)
	scoreboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(scoreboard)
	var score_group := VBoxContainer.new()
	score_group.add_theme_constant_override("separation", 0)
	score_group.size_flags_horizontal = SIZE_EXPAND_FILL
	score_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scoreboard.add_child(score_group)
	_hud_label(score_group, "HUD_SCORE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	score_label = _hud_label(score_group, "0", DesignTokens.SCORE, DesignTokens.TEXT_PRIMARY)
	ArcadeTypography.use_tabular(score_label)

	var time_group := VBoxContainer.new()
	time_group.add_theme_constant_override("separation", 0)
	time_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_group.alignment = BoxContainer.ALIGNMENT_END
	scoreboard.add_child(time_group)
	_duration_label = _hud_label(time_group, "", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	_duration_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label = _hud_label(time_group, "", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ArcadeTypography.use_tabular(_time_label)

	meter = RoundTimeIndicator.new()
	content.add_child(meter)
	status_label = _hud_label(content, "", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
	status_label.custom_minimum_size.y = 80
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_host = Control.new()
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_host)
	_arena_surface = ArenaSurface.new()
	_host.add_child(_arena_surface)
	_arena_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SettingsService.changed.connect(_sync_arena_contrast)
	_sync_arena_contrast()
	pause_overlay = PauseOverlay.new()
	pause_overlay.hide()
	_host.add_child(pause_overlay)
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_overlay.resume_requested.connect(_toggle_pause)
	pause_overlay.restart_requested.connect(_restart_run)
	pause_overlay.menu_requested.connect(_leave_run)
	pause_overlay.sound_changed.connect(SettingsService.set_sound)
	pause_overlay.haptics_changed.connect(SettingsService.set_haptics)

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
	_previous_best = SaveService.store.best_for_duration(run_configuration.duration_ms)
	controller.performance.restore_profiles(SaveService.store.local_performance)
	controller.begin(rules, _host, randi(), run_configuration.allow_multitouch, run_configuration)


func _process(_delta: float) -> void:
	if controller.session.phase == GameState.Phase.PLAYING:
		_update_timer(controller.round.timer.remaining_ms(), GameState.Phase.PLAYING)


func _input(event: InputEvent) -> void:
	if controller == null or not AppState.foreground:
		return
	if is_back_input(event):
		handle_back()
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


func handle_back() -> void:
	if controller == null or not AppState.foreground:
		return
	if controller.session.phase == GameState.Phase.PAUSED:
		if pause_overlay.has_confirmation():
			pause_overlay.cancel_confirmation()
	else:
		controller.pause_round()


func _toggle_pause() -> void:
	if not AppState.foreground or _leaving:
		return
	if controller.session.phase == GameState.Phase.PAUSED:
		controller.resume_round()
	else:
		controller.pause_round()


func _refresh() -> void:
	var phase: GameState.Phase = controller.session.phase
	var duration: int = controller.configuration.duration_ms
	score_label.text = str(controller.scoring.score)
	_level_badge.text = tr("CURRENT_LEVEL") % controller.current_difficulty
	_duration_label.text = tr("ROUND_DURATION") % tr(RoundDuration.label_key(duration))
	pause_button.disabled = phase not in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING]
	var tone: Color = DesignTokens.TEXT_PRIMARY
	match phase:
		GameState.Phase.COUNTDOWN:
			status_label.text = "ROUND_READY"
			if controller.round.mini_game.context.modifier != null:
				status_label.text = "%s  ·  %s" % [tr("ROUND_READY"), tr("CHALLENGE_COMBINATION")]
			tone = DesignTokens.ACCENT
			_update_timer(duration, phase)
		GameState.Phase.PLAYING:
			status_label.text = "ROUND_GO"
			tone = DesignTokens.PRIMARY
			_update_timer(controller.round.timer.remaining_ms(), phase)
		GameState.Phase.ROUND_SUCCESS:
			var milestone: bool = not controller.combo.key.is_empty()
			status_label.text = String(controller.combo.key) if milestone else "ROUND_SUCCESS"
			tone = DesignTokens.REWARD if milestone else DesignTokens.PRIMARY
			_update_timer(_settled_remaining(duration), phase)
		GameState.Phase.ROUND_FAILED:
			status_label.text = controller.reason
			tone = DesignTokens.ERROR
			_update_timer(_settled_remaining(duration), phase)
		GameState.Phase.PAUSED:
			status_label.text = ""
			var remaining: int = duration if controller.session.suspended == GameState.Phase.COUNTDOWN \
				else controller.round.timer.remaining_ms()
			_update_timer(remaining, phase)
	status_label.add_theme_color_override("font_color", tone)
	if is_instance_valid(controller.round.mini_game):
		controller.round.mini_game.reduced_motion = SettingsService.reduced_motion
		controller.round.mini_game.visible = phase != GameState.Phase.PAUSED
	if phase == GameState.Phase.PAUSED:
		pause_overlay.present(controller.scoring.score, duration, SaveService.store.sound, SaveService.store.haptics)
	else:
		pause_overlay.hide()


@warning_ignore("integer_division")
func _settled_remaining(duration_ms: int) -> int:
	return maxi(0, duration_ms - controller.round.settled_elapsed_usec / 1000)


@warning_ignore("integer_division")
func _update_timer(remaining_ms: int, phase: GameState.Phase) -> void:
	var indicator := meter as RoundTimeIndicator
	indicator.display(controller.configuration.duration_ms, remaining_ms, phase)
	var tenths: int = (remaining_ms + 99) / 100
	if tenths != _shown_tenths:
		_shown_tenths = tenths
		_time_label.text = tr("REMAINING_TIME") % [tenths / 10, tenths % 10]


func _sync_arena_contrast() -> void:
	_arena_surface.high_contrast = SettingsService.high_contrast
	_arena_surface.queue_redraw()


func _hud_label(parent: Container, message: String, font_size: int, color: Color) -> Label:
	var item := Label.new()
	item.text = message
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	parent.add_child(item)
	return item


func _record_score(score: int) -> void:
	if not controller.configuration.personalized:
		SaveService.record_score(score, controller.configuration.duration_ms)
	HapticService.pulse()


func _persist_performance() -> void:
	SaveService.store.local_performance = controller.performance.export_profiles()
	SaveService.persist()


func _finish(score: int, reason: StringName) -> void:
	var summary: RunPerformance = controller.performance.summary()
	SaveService.record_completed_run(summary, controller.configuration.duration_ms,
		controller.configuration.personalized)
	_persist_performance()
	SceneRouter.game_over(score, reason, _restart_configuration(), summary, _previous_best)


func _restart_configuration() -> RunConfiguration:
	var snapshot: RunConfigurationSnapshot = controller.configuration
	return RunConfiguration.new(snapshot.duration_ms, snapshot.allow_multitouch,
		snapshot.personalized, snapshot.allow_color_only)


func _restart_run() -> void:
	if _leaving or not AppState.foreground or controller.session.phase != GameState.Phase.PAUSED:
		return
	_leaving = true
	_persist_performance()
	SceneRouter.play(_restart_configuration())


func _leave_run() -> void:
	if _leaving or not AppState.foreground or controller.session.phase != GameState.Phase.PAUSED:
		return
	_leaving = true
	_persist_performance()
	SceneRouter.menu()

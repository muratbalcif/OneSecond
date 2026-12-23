extends SafeScreen

@export var rules: GameRules

var run_configuration: RunConfiguration

var controller: GameController
var score_label: Label
var status_label: ChallengePrompt
var meter: CircularTimer
var pause_button: Button
var help_button: Button
var pause_overlay: PauseOverlay
var _host: Control
var _arena_surface: ArenaSurface
var _mode_status: Label
var _mode_label: Label
var _hearts: LifeIndicators
var _session_seconds_shown: int = -1
var _session_warning_played: bool = false
var _level_badge: Label
var _duration_label: Label
var _previous_best: int = -1
var _progression_at_start: Dictionary = {}
var _leaving: bool = false
var _feedback_player: FeedbackPlayer
var _hud: GameplayHUD
var _quick_help: QuickHelpSheet
var _help_pausing: bool
var _revive_popup: RevivePopup
var _revive_offered: bool
var _last_awarded_score: int
var _feedback_round_id: int = 0
var _feedback_token: int = FeedbackCoordinator.GLOBAL
var _result_token: int
var _shown_level: int = 1
var _last_phase: GameState.Phase = GameState.Phase.IDLE
var _input_point: Vector2 = Vector2.INF

var _analytics_mode: String
var _analytics_config_version: int = 0
var _analytics_game: String
var _analytics_difficulty: int
var _analytics_running: bool
var _analytics_run_seen: bool


func _ready() -> void:
	super()
	content.add_theme_constant_override("separation", 12)

	_hud = GameplayHUD.new()
	content.add_child(_hud)
	var header := HBoxContainer.new()
	header.name = "GameplayControls"
	header.mouse_filter = MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", ArenaPremiumTheme.px(10))
	_hud.add_child(header)
	_hud.move_child(header, 0)
	pause_button = _hud_button("", "ACTION_PAUSE")
	pause_button.icon = ArcadeIcons.texture(&"pause")
	pause_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_button.expand_icon = true
	pause_button.add_theme_constant_override("icon_max_width", 44)
	pause_button.pressed.connect(_toggle_pause)
	header.add_child(pause_button)
	var badge := PanelContainer.new()
	badge.theme_type_variation = &"StatCard"
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(badge)
	_level_badge = _hud_label(badge, "", ArenaPremiumTheme.px(15), DesignTokens.TEXT_PRIMARY)
	var header_space := Control.new()
	header_space.mouse_filter = MOUSE_FILTER_IGNORE
	header_space.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(header_space)
	help_button = _hud_button("?", "GAME_HELP")
	help_button.pressed.connect(_show_help)
	header.add_child(help_button)
	_hud.mount_score(self)
	_hud.mount_timer()
	score_label = _hud.score

	# Mode, round length and mode status share one quiet caption line.
	var caption := HBoxContainer.new()
	caption.alignment = BoxContainer.ALIGNMENT_CENTER
	caption.add_theme_constant_override("separation", 20)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(caption)
	_mode_label = _hud_label(caption, "", DesignTokens.CAPTION, DesignTokens.ACCENT)
	_duration_label = _hud_label(caption, "", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	_mode_status = _hud_label(caption, "", DesignTokens.CAPTION, DesignTokens.REWARD)
	_mode_status.hide()

	meter = _hud.timer
	status_label = ChallengePrompt.new()
	status_label.configure()
	status_label.add_theme_font_size_override("normal_font_size", ArenaPremiumTheme.px(14))
	content.add_child(status_label)
	# Reserve two lines so wrapped feedback fits without moving the arena between phases.
	var status_font: Font = status_label.get_theme_font("normal_font")
	var line_height: float = status_font.get_height(ArenaPremiumTheme.px(14))
	status_label.custom_minimum_size.y = ceilf(line_height * 2.0 + 8.0)

	_host = Control.new()
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_host)
	_arena_surface = ArenaSurface.new()
	_host.add_child(_arena_surface)
	_arena_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_feedback_player = FeedbackPlayer.new()
	_host.add_child(_feedback_player)
	_feedback_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_feedback_player.z_index = 4
	FeedbackService.presented.connect(_on_feedback)
	FeedbackService.cancelled.connect(_on_feedback_cancelled)
	_result_token = FeedbackService.reserve_token()
	SettingsService.changed.connect(_sync_arena_contrast)
	_sync_arena_contrast()
	# OS-39: full-screen modal over the whole HUD, not just the arena.
	pause_overlay = PauseOverlay.new()
	pause_overlay.hide()
	add_child(pause_overlay)
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_overlay.resume_requested.connect(_toggle_pause)
	pause_overlay.restart_requested.connect(_restart_run)
	pause_overlay.menu_requested.connect(_leave_run)
	pause_overlay.sound_changed.connect(SettingsService.set_sound)
	pause_overlay.haptics_changed.connect(SettingsService.set_haptics)
	_quick_help = QuickHelpSheet.new()
	add_child(_quick_help)
	_quick_help.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_update_insets()
	_quick_help.continued.connect(_close_help)


	_revive_popup = RevivePopup.new()
	add_child(_revive_popup)
	_revive_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_revive_popup.finished.connect(_revive_answered)

	controller = GameController.new()
	controller.revive_offer = _offer_revive
	add_child(controller)
	controller.changed.connect(_refresh)
	controller.round_scored.connect(_record_score)
	controller.round_began.connect(_analytics_round_began)
	controller.round_observed.connect(_analytics_round_observed)
	controller.finished.connect(_finish)
	controller.progression_event.connect(_queue_progression)
	controller.progression_clock = ProgressionService.clock
	controller.set_foreground(AppState.foreground)
	AppState.foreground_changed.connect(controller.set_foreground)
	if run_configuration == null:
		run_configuration = RunConfiguration.new(
			SaveService.store.round_duration_ms,
			not SettingsService.one_handed,
			SettingsService.adaptive_practice,
		)
	if run_configuration.mode_id == &"zen":
		meter.hide()
		var practice_actions := HBoxContainer.new()
		content.add_child(practice_actions)
		for key: String in ["RETRY_CHALLENGE", "SKIP_CHALLENGE", "END_PRACTICE"]:
			var action := Button.new()
			action.text = key
			action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			action.custom_minimum_size.y = DesignTokens.TOUCH
			match key:
				"RETRY_CHALLENGE": action.pressed.connect(controller.retry_practice)
				"SKIP_CHALLENGE": action.pressed.connect(controller.skip_practice)
				_: action.pressed.connect(controller.end_practice)
			practice_actions.add_child(action)
	if run_configuration.mode_id == &"survival":
		_hearts = LifeIndicators.new()
		_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var controls: Node = help_button.get_parent()
		controls.add_child(_hearts)
		controls.move_child(_hearts, help_button.get_index())
	# Competitive daily runs get no mid-round guide.
	help_button.visible = run_configuration.daily_challenge == null
	_previous_best = SaveService.store.best_for_mode(run_configuration.mode_id, run_configuration.duration_ms, run_configuration.selected_category)
	ProgressionService.flush()
	_progression_at_start = ProgressionService.progression.data.duplicate(true)
	if run_configuration.daily_challenge != null:
		_previous_best = int(_progression_at_start["daily_challenges"].get(run_configuration.daily_challenge.id, 0))
	else:
		controller.performance.restore_profiles(SaveService.store.performance_for(run_configuration.snapshot()),
			run_configuration.mode_id == &"zen")
	var resume: ResultSession = ResultSessionService.take_resume()
	if resume != null:
		_last_awarded_score = resume.raw_score
		_previous_best = resume.previous_best
		_result_token = resume.result_token
		_progression_at_start = resume.progression_baseline.duplicate(true)
		ResultSessionService.active = resume
		controller.revives_used = int(resume.continue_used)
	if MonetizationService.revives_left(run_configuration.mode_id, 0) > 0 \
			and MonetizationService.rewarded_state(MonetizationService.PLACEMENT_GAME_OVER_CONTINUE) != "ready":
		MonetizationService.preload_game_over_rewarded()
	_analytics_mode = "daily" if run_configuration.daily_challenge != null else String(run_configuration.mode_id)
	if not run_configuration.practice_game.is_empty():
		_analytics_mode = "practice" # One chosen game on repeat must not look like a rotation fault.
	_analytics_run_seen = resume != null
	# Read together with the snapshot: the version reported is the one this run actually applies.
	_analytics_config_version = OnlineService.live_games_version()
	controller.exposure = RotationHistory.new(SaveService.store.rotation_payload())
	controller.preferred_games = PlayLevel.recommended(rules.registry,
		PlayLevel.for_duration(SaveService.store.round_duration_ms))
	controller.begin(rules, _host, randi(), run_configuration.allow_multitouch, run_configuration, resume,
		OnlineService.live_games_snapshot())


func _process(_delta: float) -> void:
	if controller == null or controller.session == null:
		return
	if controller.configuration.mode_id == &"marathon":
		_update_session_hud()
	if controller.session.phase == GameState.Phase.PLAYING and controller.configuration.mode_id != &"zen":
		var remaining: int = controller.round.timer.remaining_ms()
		_update_timer(remaining, GameState.Phase.PLAYING)


func _update_session_hud() -> void:
	_mode_status.show()
	var remaining: int = controller.configuration.session_duration_ms
	if controller._session_started:
		remaining = controller.session_clock.remaining_ms()
	elif controller.session.phase == GameState.Phase.GAME_OVER:
		remaining = maxi(0, remaining - controller.performance.summary().session_active_ms)
	var seconds: int = ceili(remaining / 1000.0)
	if seconds != _session_seconds_shown:
		_session_seconds_shown = seconds
		_mode_status.text = tr("SESSION_TIME") % seconds
	if controller.session.phase == GameState.Phase.PLAYING and controller._session_started \
			and remaining > 0 and remaining <= 10000 and not _session_warning_played \
			and SaveService.store.time_warnings:
		_session_warning_played = FeedbackService.play(FeedbackEvent.Kind.SESSION_WARNING, _feedback_token)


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
			_submit_game_input(event)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		var input_type: MiniGameDefinition.InputType = controller.round.mini_game.context.definition.input_type
		if input_type in [MiniGameDefinition.InputType.DRAG, MiniGameDefinition.InputType.SWIPE] or (
				input_type == MiniGameDefinition.InputType.MULTITOUCH and event is InputEventScreenDrag):
			_submit_game_input(event)
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		# Releases reach the recognizer even over UI so an owned gesture always ends.
		var inside: bool = Rect2(Vector2.ZERO, _host.size).has_point(TouchTarget.local_point(_host, event.position))
		if inside or not event.pressed:
			_submit_game_input(event)


func _submit_game_input(event: InputEvent) -> void:
	if event.device != InputEvent.DEVICE_ID_EMULATION and (event is InputEventScreenTouch or event is InputEventMouseButton):
		_input_point = TouchTarget.local_point(_host, event.position)
	controller.submit_input(event)
	_input_point = Vector2.INF


func handle_back() -> void:
	if controller == null or not AppState.foreground:
		return
	if _revive_popup.visible:
		_revive_popup.go_back()
		return
	if _quick_help.visible:
		_close_help()
		return
	if controller.session.phase == GameState.Phase.PAUSED:
		if pause_overlay.is_counting():
			pause_overlay.cancel_countdown()
		elif pause_overlay.has_confirmation():
			pause_overlay.cancel_confirmation()
	else:
		controller.pause_round()


## Runs that would end on this miss may continue for a watched ad. No ad ready means no offer: straight to the result.
func _offer_revive() -> bool:
	var left: int = 0 if run_configuration.daily_challenge != null \
		else MonetizationService.revives_left(run_configuration.mode_id, controller.revives_used)
	if left <= 0 or MonetizationService.rewarded_state(MonetizationService.PLACEMENT_GAME_OVER_CONTINUE) != "ready":
		return false
	_revive_offered = true
	# Each life has its own reward id, so one watched ad can never pay twice.
	var source: String = controller.run_id() if controller.revives_used == 0 \
		else "%s:r%d" % [controller.run_id(), controller.revives_used]
	_revive_popup.present(source, run_configuration.mode_id, left)
	return true


func _revive_answered(granted: bool) -> void:
	if granted:
		controller.revive()
	else:
		controller.decline_revive()


func _toggle_pause() -> void:
	if not AppState.foreground or _leaving:
		return
	if controller.session.phase == GameState.Phase.PAUSED:
		if pause_overlay.is_counting():
			return
		controller.resume_round()
	else:
		controller.pause_round()


func _show_help() -> void:
	if not AppState.foreground or _leaving or run_configuration.daily_challenge != null \
			or controller.session.phase not in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING]:
		return
	var game: BaseMiniGame = controller.round.mini_game
	if not is_instance_valid(game):
		return
	var guide: String = _live_instruction("guide_key")
	var category: StringName = game.context.definition.category
	_help_pausing = true
	controller.pause_round()
	if controller.session.phase == GameState.Phase.PAUSED and \
			controller.session.suspended in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING]:
		_quick_help.present(guide, category, game.context.definition.id)
		OnlineService.track_analytics("minigame_help", {"game":String(game.context.definition.id),"stage":"hint"})
	else:
		_help_pausing = false
		_refresh()


## OS45: the first time a game appears in a local mode, show its quick help before the timer starts.
## Never in Daily or competitive rounds (those reject help pauses); stored per game id and tutorial version.
func _first_encounter_tutorial(phase: GameState.Phase) -> void:
	if phase != GameState.Phase.COUNTDOWN or _help_pausing or run_configuration == null \
			or run_configuration.daily_challenge != null or controller.round.mini_game == null:
		return
	var game: BaseMiniGame = controller.round.mini_game
	if not is_instance_valid(game) or game.competitive() or game.context == null:
		return
	var id: StringName = game.context.definition.id
	if not GameCatalog.has_tutorial(id) or SaveService.store.tutorial_seen(id):
		return
	SaveService.store.mark_tutorial_seen(id)
	_show_help.call_deferred()


func _close_help() -> void:
	if not AppState.foreground or not _help_pausing:
		return
	_quick_help.hide()
	_help_pausing = false
	controller.resume_round()
	help_button.grab_focus()


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(GameplayHUD.background())


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	if is_instance_valid(_quick_help):
		_quick_help.apply_safe_rect(safe, bounds)


func _hud_button(label: String, name_key: String) -> Button:
	var item := Button.new()
	item.text = label
	item.tooltip_text = name_key
	item.accessibility_name = name_key
	item.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	item.custom_minimum_size = Vector2.ONE * DesignTokens.HUD_BUTTON
	item.size_flags_vertical = SIZE_SHRINK_CENTER
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var surface := StyleBoxFlat.new()
		surface.bg_color = Color("#171B30") if state in ["normal", "focus", "disabled"] else Color("#27224B")
		surface.border_color = Color("#9D7FF2") if state == "focus" else Color("#7467B3")
		surface.set_border_width_all(ArenaPremiumTheme.px(1))
		surface.set_corner_radius_all(ArenaPremiumTheme.px(22 if label == "?" else 15))
		if state == "focus":
			surface.draw_center = false
		item.add_theme_stylebox_override(state, surface)
	return item


func _live_instruction(field: String) -> String:
	var key: String = controller.round_instruction(field)
	if key.is_empty():
		return ""
	var message: String = tr(key)
	return message if message != key and message.length() <= 100 and not message.contains("\n") else ""


func _refresh() -> void:
	var phase: GameState.Phase = controller.session.phase
	_first_encounter_tutorial(phase)
	var duration: int = controller.configuration.duration_ms
	_hud.display_score(controller.scoring.score, controller.combo.streak)
	var definition: GameModeDefinition = GameModeRegistry.by_id(controller.configuration.mode_id)
	_mode_label.text = String(definition.name_key) if definition != null else ""
	if controller.configuration.daily_challenge != null:
		_mode_label.text = "PROG_DAILY"
		_mode_status.show()
		_mode_status.text = tr("PROG_DAILY_ROUND") % [mini(controller.session.round_id, DailyChallenge.ROUND_COUNT), DailyChallenge.ROUND_COUNT]
	elif controller.configuration.mode_id == &"survival":
		# Hearts in the HUD carry the count; the text stays for screen readers only.
		_hearts.accessibility_name = tr("LIVES_REMAINING") % controller.lives
		_hearts.display(controller.lives)
	elif controller.configuration.mode_id == &"category_master":
		_mode_status.show()
		_mode_status.text = "CATEGORY_" + String(controller.configuration.selected_category).to_upper()
	_level_badge.text = tr("CURRENT_LEVEL") % controller.current_difficulty
	_duration_label.text = tr("MODE_ZEN") if controller.configuration.mode_id == &"zen" else tr("ROUND_DURATION") % tr(RoundDuration.label_key(duration))
	help_button.disabled = phase not in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING]
	pause_button.disabled = phase not in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING, GameState.Phase.ROUND_SUCCESS, GameState.Phase.ROUND_FAILED, GameState.Phase.PAUSED]
	var tone: Color = DesignTokens.TEXT_PRIMARY
	match phase:
		GameState.Phase.COUNTDOWN:
			status_label.show_instruction("ROUND_READY")
			if controller.round.mini_game.context.modifier != null:
				status_label.show_instruction("%s  ·  %s" % [tr("ROUND_READY"), tr("CHALLENGE_COMBINATION")])
			var tutorial: String = _live_instruction("tutorial_key")
			if not tutorial.is_empty() and controller.round.mini_game.context.modifier == null:
				status_label.show_instruction(tutorial)
			tone = DesignTokens.ACCENT
			_update_timer(duration, phase)
		GameState.Phase.PLAYING:
			status_label.show_instruction("ROUND_GO")
			tone = DesignTokens.PRIMARY
			_update_timer(controller.round.timer.remaining_ms(), phase)
		GameState.Phase.ROUND_SUCCESS:
			var milestone: bool = not controller.combo.key.is_empty()
			status_label.show_instruction(String(controller.combo.key) if milestone else "ROUND_SUCCESS", true, false)
			tone = DesignTokens.REWARD if milestone else DesignTokens.PRIMARY
			_update_timer(_settled_remaining(duration), phase)
		GameState.Phase.ROUND_FAILED:
			status_label.show_instruction(controller.reason, true, false)
			tone = DesignTokens.ERROR
			_update_timer(_settled_remaining(duration), phase)
		GameState.Phase.PAUSED:
			status_label.show_instruction("")
			var remaining: int = duration if controller.session.suspended == GameState.Phase.COUNTDOWN \
				else controller.round.timer.remaining_ms()
			_update_timer(remaining, phase)
		_:
			_update_timer(meter.value, phase)
	status_label.add_theme_color_override("default_color", tone)
	if is_instance_valid(controller.round.mini_game):
		controller.round.mini_game.reduced_motion = SettingsService.reduced_motion
		controller.round.mini_game.visible = phase != GameState.Phase.PAUSED
	if phase == GameState.Phase.PAUSED and not _help_pausing:
		var subtitle: String = "%s  ·  %s" % [tr(_mode_label.text), tr("CURRENT_LEVEL") % controller.current_difficulty]
		pause_overlay.present(controller.scoring.score, duration, SaveService.store.sound, SaveService.store.haptics,
			subtitle, tr("MODE_ZEN") if controller.configuration.mode_id == &"zen" else "")
	else:
		pause_overlay.hide()
	if phase != GameState.Phase.PAUSED:
		_quick_help.hide()
	_present_phase(phase)
	_last_phase = phase


func _present_phase(phase: GameState.Phase) -> void:
	if _last_phase == GameState.Phase.PAUSED and phase != GameState.Phase.PAUSED:
		AudioService.set_music_state(&"gameplay")
		FeedbackService.resume_round(_feedback_token)
	match phase:
		GameState.Phase.PREPARING, GameState.Phase.GAME_OVER:
			FeedbackService.end_round(_feedback_token)
		GameState.Phase.COUNTDOWN:
			if controller.session.round_id != _feedback_round_id:
				_feedback_round_id = controller.session.round_id
				_feedback_token = FeedbackService.begin_round()
				controller.round.mini_game.progressed.connect(_partial_success.bind(_feedback_token))
				FeedbackService.play(FeedbackEvent.Kind.ROUND_READY, _feedback_token)
				if controller.current_difficulty > _shown_level:
					status_label.show_instruction(tr("LEVEL_UP") % controller.current_difficulty)
					FeedbackService.play(FeedbackEvent.Kind.LEVEL_UP, _feedback_token, Vector2.INF, controller.current_difficulty)
				_shown_level = controller.current_difficulty
			elif _last_phase == GameState.Phase.PAUSED:
				FeedbackService.resume_round(_feedback_token)
		GameState.Phase.PLAYING:
			if _last_phase == GameState.Phase.PAUSED:
				FeedbackService.resume_round(_feedback_token)
			else:
				FeedbackService.play(FeedbackEvent.Kind.ROUND_START, _feedback_token)
		GameState.Phase.PAUSED:
			FeedbackService.pause_round(_feedback_token)
			AudioService.set_music_state(&"")
		GameState.Phase.ROUND_SUCCESS:
			_arena_surface.flash(DesignTokens.PRIMARY, SettingsService.reduced_motion)
			var hit: Vector2 = _input_point if controller.round.settled_by_input else Vector2.INF
			var strength: int = _combo_strength()
			FeedbackService.play(FeedbackEvent.Kind.ROUND_SUCCESS, _feedback_token, hit, strength)
			if strength > 0:
				FeedbackService.play(FeedbackEvent.Kind.COMBO_MILESTONE, _feedback_token, Vector2.INF, strength)
		GameState.Phase.ROUND_FAILED:
			if controller.reason == &"PRACTICE_SKIPPED":
				FeedbackService.end_round(_feedback_token)
				return
			_arena_surface.flash(DesignTokens.ERROR, SettingsService.reduced_motion)
			var kind: FeedbackEvent.Kind = FeedbackEvent.Kind.ROUND_TIMEOUT if controller.reason == &"ROUND_TIMEOUT" else FeedbackEvent.Kind.ROUND_FAILURE
			if controller.configuration.mode_id == &"survival" and controller.lives > 0:
				kind = FeedbackEvent.Kind.LAST_LIFE if controller.lives == 1 else FeedbackEvent.Kind.LIFE_LOST
				if controller.lives == 1:
					_mode_status.show()
					_mode_status.text = "LAST_LIFE"
			elif controller.configuration.mode_id == &"zen":
				kind = FeedbackEvent.Kind.PRACTICE_MISS
			var hit: Vector2 = _input_point if controller.round.settled_by_input else Vector2.INF
			FeedbackService.play(kind, _feedback_token, hit, _failure_variant(controller.reason))


func _partial_success(token: int) -> void:
	if token != _feedback_token or token != FeedbackService.coordinator.active_token \
			or controller.session.phase != GameState.Phase.PLAYING or not is_instance_valid(controller.round.mini_game):
		return
	var kind: FeedbackEvent.Kind = FeedbackEvent.Kind.PARTIAL_SUCCESS
	if controller.round.mini_game.context.definition.id == &"drag_to_target":
		kind = FeedbackEvent.Kind.TARGET_HIT
	FeedbackService.play(kind, token, _input_point)


func _on_feedback(event: FeedbackEvent) -> void:
	if event.token != _feedback_token or event.token == FeedbackCoordinator.GLOBAL:
		return
	var reduced: bool = SettingsService.reduced_motion
	var intensity: int = SaveService.store.effect_intensity
	_feedback_player.display(FeedbackEvent.NAMES[event.kind], event.point, reduced, event.strength, intensity)


func _on_feedback_cancelled(token: int) -> void:
	if token == _feedback_token:
		_feedback_player.cancel()
		_hud.animation.cancel()


func _combo_strength() -> int:
	if controller.combo.key.is_empty():
		return 0
	match controller.combo.streak:
		5: return 1
		10: return 2
		25: return 3
		50: return 4
	return 5


func _failure_variant(reason: StringName) -> int:
	match reason:
		&"ROUND_WRONG_DIRECTION", &"ROUND_WRONG_DROP", &"ROUND_WRONG_TOUCH", &"ROUND_WRONG_SEQUENCE": return 2
		&"ROUND_MISSED_TARGET", &"ROUND_WRONG_LANE", &"ROUND_LEFT_PATH": return 3
		&"ROUND_BAD_TIMING", &"ROUND_EARLY_RELEASE", &"ROUND_LATE_RELEASE", &"ROUND_EARLY_TAP", &"ROUND_MISSED_BEAT": return 4
		&"ROUND_COLLISION": return 5
		&"ROUND_FORBIDDEN_TAP": return 6
	return 1


func _exit_tree() -> void:
	_analytics_close_round()
	if _analytics_running:
		OnlineService.track_analytics("game_end", {"mode":_analytics_mode,"outcome":"abandoned"})
	FeedbackService.end_round(_feedback_token)


func _analytics_round_began(id: StringName, difficulty: int) -> void:
	_analytics_close_round()
	if not _analytics_running:
		_analytics_running = true
		if not _analytics_run_seen:
			var start: Dictionary = {"mode":_analytics_mode}
			if _analytics_mode != "daily":
				start["config_version"] = _analytics_config_version
			OnlineService.track_analytics("game_start", start)
			if _analytics_mode == "daily":
				OnlineService.track_analytics("challenge", {"mode":"daily","stage":"started"})
		_analytics_run_seen = true
	_analytics_game = String(id)
	_analytics_difficulty = clampi(difficulty, 1, 10)
	var selected: Dictionary = {"mode":_analytics_mode,"game":_analytics_game,"difficulty":_analytics_difficulty}
	if not controller.selection.is_empty():
		if run_configuration.practice_game.is_empty():
			SaveService.remember_rotation(controller.exposure)
		selected.merge({"fingerprint":controller.selection["fingerprint"],"relaxed":String(controller.selection["relaxed"]),
			"rejected":mini(controller.selection["rejected"], 99)})
	OnlineService.track_analytics("minigame_selected", selected)


func _analytics_round_observed(sample: RoundPerformance) -> void:
	if _analytics_game.is_empty():
		return
	var outcome: String = "success" if sample.success else ("timeout" if sample.reason == &"ROUND_TIMEOUT" else "failed")
	var fields: Dictionary = {"mode":_analytics_mode,"game":_analytics_game,"difficulty":_analytics_difficulty,"outcome":outcome}
	if sample.success and sample.reaction_usec >= 1000:
		var reaction: int = floori(sample.reaction_usec / 1000.0)
		if reaction <= 60000:
			fields["reaction_ms"] = reaction
	OnlineService.track_analytics("minigame_outcome", fields)
	_analytics_game = ""


func _analytics_close_round() -> void:
	if _analytics_game.is_empty():
		return
	OnlineService.track_analytics("minigame_outcome",
		{"mode":_analytics_mode,"game":_analytics_game,"difficulty":_analytics_difficulty,"outcome":"abandoned"})
	_analytics_game = ""


@warning_ignore("integer_division")
func _settled_remaining(duration_ms: int) -> int:
	return maxi(0, duration_ms - controller.round.settled_elapsed_usec / 1000)


func _update_timer(remaining_ms: int, phase: GameState.Phase) -> void:
	if controller.configuration.mode_id != &"zen":
		_hud.display_time(controller.session.round_id, controller.configuration.duration_ms, remaining_ms, phase)


func _sync_arena_contrast() -> void:
	if SettingsService.reduced_motion or SaveService.store.effect_intensity == 0:
		_feedback_player.cancel()
		_hud.animation.cancel()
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
	var point: Vector2 = _input_point if _input_point.is_finite() else _host.size * 0.5
	_hud.animation.award(controller.session.round_id, score - _last_awarded_score,
		_host.get_global_transform_with_canvas() * point,
		not SettingsService.reduced_motion and SaveService.store.effect_intensity > 0)
	_last_awarded_score = score
	SaveService.record_competitive_round(controller.configuration, score)


func _queue_progression(event: ProgressionEvent) -> void:
	if event.kind == ProgressionEvent.Kind.ROUND_SUCCEEDED and controller.configuration.record_eligible:
		CosmeticService.earn(event.event_id, 1, "competitive_round", true)
	if event.kind == ProgressionEvent.Kind.RUN_COMPLETED and controller.configuration.record_eligible:
		event.personal_best = event.score > _previous_best
		if event.rounds > 0:
			CosmeticService.earn(event.event_id, 5, "competitive_run", true)
	ProgressionService.enqueue(event)


func _persist_performance() -> void:
	if controller.configuration.daily_challenge != null:
		return
	SaveService.store.set_performance_for(controller.configuration, controller.performance.export_profiles())
	SaveService.persist()


func _finish(score: int, reason: StringName) -> void:
	_analytics_close_round()
	_analytics_running = false
	var summary: RunPerformance = controller.performance.summary()
	# Flush round-level progression only; RUN_COMPLETED waits for finalization.
	ProgressionService.flush()
	var session: ResultSession = ResultSessionService.capture_from_gameplay(
		controller, _previous_best, _result_token, _progression_at_start)
	# The offer was already made during the run; the result screen does not repeat it.
	session.continue_used = session.continue_used or _revive_offered
	session.failure_reason = reason
	session.raw_score = score
	session.rewarded_score = score if session.reward_multiplier <= 1 else session.rewarded_score
	if MonetizationService.can_request_ads() and (ResultSessionService.offer_continue_eligible(session) \
			or ResultSessionService.offer_double_eligible(session)):
		_collect_progression(summary)
		SceneRouter.game_over(score, reason, _restart_configuration(), summary, _previous_best, _result_token)
		return
	controller.emit_run_completed_if_needed()
	ProgressionService.flush()
	_collect_progression(summary)
	if summary.progression_first_daily and run_configuration != null and run_configuration.daily_challenge != null:
		CosmeticService.earn("daily:" + run_configuration.daily_challenge.id + ":first_complete", 75, "daily_challenge")
	for achievement_id: String in summary.progression_achievements:
		CosmeticService.earn("achievement:" + achievement_id, 10 + posmod(achievement_id.hash(), 91), "achievement")
	MonetizationService.record_run("daily" if controller.configuration.daily_challenge != null \
		else String(controller.configuration.mode_id), true)
	if controller.configuration.daily_challenge == null:
		SaveService.record_completed_run(summary, controller.configuration.duration_ms,
			controller.configuration.personalized)
		_persist_performance()
	else:
		summary.challenge_id = controller.configuration.daily_challenge.id
	session.finalized = true
	session.run_completed_emitted = true
	ResultSessionService.mark_finalized(session)
	SceneRouter.game_over(score, reason, _restart_configuration(), summary, _previous_best, _result_token)


func _collect_progression(summary: RunPerformance) -> void:
	var current: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = current["profile"]
	var previous: Dictionary = _progression_at_start["profile"]
	summary.progression_xp = int(profile["total_xp"]) - int(previous["total_xp"])
	summary.progression_first_daily = int(profile["completed_daily_challenges"]) > int(previous["completed_daily_challenges"])
	for id: String in current["unlocked_achievements"]:
		if not _progression_at_start["unlocked_achievements"].has(id):
			summary.progression_achievements.append(id)
	for id: String in current["reward_ledger"]:
		if id.begins_with("mission:") and not _progression_at_start["reward_ledger"].has(id):
			summary.progression_missions += 1


func _restart_configuration() -> RunConfiguration:
	var snapshot: RunConfigurationSnapshot = controller.configuration
	if snapshot.daily_challenge != null:
		return snapshot.daily_challenge.configuration()
	return RunConfiguration.new(snapshot.duration_ms, snapshot.allow_multitouch,
		snapshot.personalized, snapshot.allow_color_only, snapshot.mode_id, snapshot.selected_category, snapshot.practice_difficulty, snapshot.seed)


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

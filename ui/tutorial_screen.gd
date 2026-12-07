extends SafeScreen

## Onboarding (OS-16 flow, premium redesign): Welcome → live tutorial (color, shape, reaction on the real
## mini-game engine) → speed → starter reward. Skip, resume (persisted step) and replay from Settings are kept;
## the starter reward is granted once (wallet transaction id) and only on a first run.

enum Step { WELCOME, TUTORIAL, SPEED, COMPLETE }

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const W = preload("res://ui/onboarding/onboarding_widgets.gd")
const STEPS: int = 4
const CHALLENGES: Array[Dictionary] = [
	{"id": &"color_choice", "seed": 7, "title": "ONBOARD_MECHANIC_COLOR"},
	{"id": &"odd_shape", "seed": 42, "title": "ONBOARD_MECHANIC_SHAPE"},
	{"id": &"tap_target", "seed": 3, "title": "ONBOARD_MECHANIC_REACTION"},
]
const SPEEDS: Array[Dictionary] = [
	{"ms": 5000, "title": "ONBOARD_SPEED_RELAXED", "duration": "ONBOARD_SPEED_RELAXED_BODY",
		"body": "ONBOARD_SPEED_RELAXED_DESC", "icon": "speed_relaxed", "tone": W.RELAXED},
	{"ms": 3000, "title": "ONBOARD_SPEED_BALANCED", "duration": "ONBOARD_SPEED_BALANCED_BODY",
		"body": "ONBOARD_SPEED_BALANCED_DESC", "icon": "speed_balanced", "tone": W.CYAN},
	{"ms": 1000, "title": "ONBOARD_SPEED_EXTREME", "duration": "ONBOARD_SPEED_EXTREME_BODY",
		"body": "ONBOARD_SPEED_EXTREME_DESC", "icon": "speed_extreme", "tone": W.EXTREME},
]

var _step: int = Step.WELCOME
var _challenge_index: int = 0
var _selected_ms: int = 3000
var _replay: bool = false
var _step_label: Label
var _skip: Button
var _body: VBoxContainer
var _cta_slot: VBoxContainer
var _dots: HBoxContainer
var _primary: NeonButton
var _runner: TutorialChallengeRunner
var _speed_row: HBoxContainer


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	_replay = SaveService.store.onboarding_complete
	_step = clampi(SaveService.store.onboarding_step, 0, STEPS - 1) if not _replay else Step.WELCOME
	# First run defaults to Balanced; a replay starts from the player's saved speed.
	_selected_ms = RoundDuration.normalize(SaveService.store.round_duration_ms) if _replay else 3000
	if _selected_ms not in [1000, 3000, 5000]:
		_selected_ms = 3000
	content.add_theme_constant_override("separation", T.px(10))
	var header := HBoxContainer.new()
	header.name = "Header"
	content.add_child(header)
	_step_label = T.label(self, "", 14.0, W.TEXT_SECONDARY, 0.6)
	_step_label.name = "StepCounter"
	_step_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_step_label)
	_skip = Button.new()
	_skip.name = "Skip"
	_skip.flat = true
	_skip.text = "SKIP"
	_skip.focus_mode = Control.FOCUS_ALL
	_skip.custom_minimum_size = Vector2(T.px(64), T.px(48))
	_skip.add_theme_font_size_override("font_size", T.px(16))
	_skip.add_theme_font_override("font", T.font(self, 0.8))
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
		_skip.add_theme_color_override("font%s_color" % state, W.TEXT)
	_skip.pressed.connect(_skip_flow)
	header.add_child(_skip)
	_body = VBoxContainer.new()
	_body.name = "StepBody"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(10))
	content.add_child(_body)
	_cta_slot = VBoxContainer.new()
	_cta_slot.name = "CtaSlot"
	content.add_child(_cta_slot)
	_dots = W.dots(content, STEPS)
	_show_step(false)


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	var side: int = T.px(20) + int(maxf(0.0, (bounds.size.x - T.px(560)) * 0.5))
	_margin.add_theme_constant_override("margin_left", side + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", side + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", T.px(6) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", T.px(12) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func _input(event: InputEvent) -> void:
	# Must use _input (not _unhandled_input): the mini-game Control absorbs GUI
	# touches, so unhandled never fires and odd-shape taps appear dead.
	if _step == Step.TUTORIAL and _runner != null:
		if event is InputEventScreenTouch or event is InputEventMouseButton:
			if _runner.handles_viewport_point(event.position) or not event.pressed:
				_runner.handle_input(event)
				if event.pressed:
					get_viewport().set_input_as_handled()
				return
	if is_back_input(event):
		handle_back()
		get_viewport().set_input_as_handled()


func handle_back() -> void:
	if _replay:
		SceneRouter.menu()
	else:
		_skip_flow()


func _show_step(animate: bool = true) -> void:
	_step_label.text = "%02d / %02d" % [_step + 1, STEPS]
	_skip.visible = _step != Step.COMPLETE
	W.set_step(_dots, _step, animate and not T.reduced_motion())
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	for child: Node in _cta_slot.get_children():
		_cta_slot.remove_child(child)
		child.queue_free()
	_primary = null
	_runner = null
	_speed_row = null
	if not _replay:
		SaveService.store.onboarding_step = _step
		SaveService.persist()
	match _step:
		Step.WELCOME: _build_welcome()
		Step.TUTORIAL: _build_tutorial()
		Step.SPEED: _build_speed()
		Step.COMPLETE: _build_complete()
	if not T.reduced_motion():
		_body.modulate.a = 0.0
		create_tween().tween_property(_body, "modulate:a", 1.0, 0.22)


func _set_cta(key: String) -> void:
	_primary = W.cta(key, _on_primary)
	_cta_slot.add_child(_primary)


## Registered mini-games, read from the registry (never a hard-coded number).
static func registered_game_count() -> int:
	var rules := load("res://data/game_rules.tres") as GameRules
	return rules.registry.definitions.filter(func(item: MiniGameDefinition) -> bool: return item != null).size() \
		if rules != null and rules.registry != null else 0


func _build_welcome() -> void:
	var stage := Control.new()
	stage.name = "WelcomeStage"
	stage.custom_minimum_size.y = T.px(160)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 3.0
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(stage)
	var backdrop := TextureRect.new()
	backdrop.name = "Lightning"
	backdrop.texture = W.texture("welcome_stage")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_theme_constant_override("separation", T.px(2))
	stage.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var logo: TextureRect = W.art(center, load("res://assets/branding/android_adaptive_foreground.svg") as Texture2D,
		96.0, "Logo")
	logo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var wordmark: TextureRect = W.art(center, load("res://assets/home/logo.svg") as Texture2D, 56.0, "Wordmark")
	wordmark.custom_minimum_size.x = T.px(260)
	wordmark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not T.reduced_motion():
		logo.resized.connect(func() -> void: logo.pivot_offset = logo.size * 0.5)
		var pulse: Tween = logo.create_tween().set_loops()
		pulse.tween_property(logo, "scale", Vector2.ONE * 1.05, 0.9).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(logo, "scale", Vector2.ONE, 0.9).set_trans(Tween.TRANS_SINE)
		var shimmer: Tween = backdrop.create_tween().set_loops()
		shimmer.tween_property(backdrop, "modulate:a", 0.7, 1.4).set_trans(Tween.TRANS_SINE)
		shimmer.tween_property(backdrop, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)
	var headline: Label = W.label(_body, "ONBOARD_WELCOME_SLOGAN", 34.0, W.TEXT, 1.0)
	headline.name = "Headline"
	var count: Label = W.label(_body, tr("ONBOARD_WELCOME_COUNT") % registered_game_count(), 16.0, W.TEXT_SECONDARY)
	count.name = "GameCount"
	count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var pad: TextureRect = W.art(_body, W.texture("gamepad"), 56.0, "Gamepad")
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.size_flags_stretch_ratio = 0.9
	if not _replay:
		var analytics := CheckButton.new()
		analytics.name = "AnalyticsConsent"
		analytics.text = "OS43G2_CONSENT"
		analytics.tooltip_text = "OS43G2_CONSENT_DETAIL"
		analytics.set_pressed_no_signal(OnlineService.analytics_consent())
		analytics.toggled.connect(OnlineService.set_analytics_consent)
		_body.add_child(analytics)
	W.spring(_body, 0.4)
	_set_cta("ONBOARD_START")


func _build_tutorial() -> void:
	_challenge_index = clampi(_challenge_index, 0, CHALLENGES.size() - 1)
	var challenge: Dictionary = CHALLENGES[_challenge_index]
	var pill: PanelContainer = W.pill(self, tr("ONBOARD_TUTORIAL_STEP") % [_challenge_index + 1, CHALLENGES.size()],
		W.PURPLE, 14.0)
	pill.name = "TutorialStep"
	(pill.get_child(0) as Label).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_body.add_child(pill)
	var heading := HBoxContainer.new()
	heading.name = "Mechanic"
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", T.px(10))
	_body.add_child(heading)
	var clock: TextureRect = T.icon("", 30, Color("#C4B5FD"))
	clock.texture = T.gm_texture("rule_stopwatch")
	heading.add_child(clock)
	var title: Label = T.label(self, String(challenge["title"]), 22.0, W.TEXT, 1.0)
	title.name = "MechanicTitle"
	heading.add_child(title)
	_runner = TutorialChallengeRunner.new()
	_runner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_runner)
	_runner.challenge_passed.connect(_on_challenge_passed)
	_runner.play(challenge["id"], int(challenge["seed"]))
	OnlineService.track_analytics("minigame_help", {"game":String(challenge["id"]),"stage":"tutorial"})
	var target: Color = _runner.target_color()
	if target.a > 0.0:
		# Large target preview next to the mechanic title; the engine's own prompt ("Tap GREEN") takes the colour too.
		var swatch := Panel.new()
		swatch.name = "TargetPreview"
		swatch.custom_minimum_size = Vector2.ONE * T.px(30)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot := StyleBoxFlat.new()
		dot.bg_color = target
		dot.set_corner_radius_all(T.px(15))
		dot.shadow_color = Color(target, 0.55)
		dot.shadow_size = T.px(6)
		swatch.add_theme_stylebox_override("panel", dot)
		heading.add_child(swatch)
		for prompt: Node in _runner.find_children("*", "ChallengePrompt", true, false):
			(prompt as Label).add_theme_color_override("font_color", target.lightened(0.15))


func _build_speed() -> void:
	var title: Label = W.label(_body, "ONBOARD_SPEED_TITLE", 32.0, W.TEXT, 1.0)
	title.name = "SpeedTitle"
	W.label(_body, "ONBOARD_SPEED_BODY", 16.0, W.TEXT_SECONDARY)
	W.spring(_body, 0.25)
	_speed_row = HBoxContainer.new()
	_speed_row.name = "SpeedCards"
	_speed_row.add_theme_constant_override("separation", T.px(8))
	_body.add_child(_speed_row)
	_fill_speed_cards()
	W.spring(_body, 0.5)
	_set_cta("CONTINUE")


func _fill_speed_cards() -> void:
	for child: Node in _speed_row.get_children():
		_speed_row.remove_child(child)
		child.queue_free()
	for option: Dictionary in SPEEDS:
		var slot := VBoxContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_constant_override("separation", T.px(-12))
		_speed_row.add_child(slot)
		var badge_room := CenterContainer.new()
		badge_room.custom_minimum_size.y = T.px(24)
		badge_room.z_index = 1
		badge_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(badge_room)
		if int(option["ms"]) == 3000:
			var badge: PanelContainer = W.pill(self, "ONBOARD_RECOMMENDED", W.MINT, 11.5)
			badge.name = "Recommended"
			(badge.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color("#123B35")
			badge_room.add_child(badge)
		var card: GradientCard = W.speed_card(option, int(option["ms"]) == _selected_ms, _select_speed)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = T.px(236)
		slot.add_child(card)


func _build_complete() -> void:
	var stage := Control.new()
	stage.name = "RewardStage"
	stage.custom_minimum_size.y = T.px(140)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 2.0
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(stage)
	for spec: Array in [["Confetti", "confetti"], ["Chest", "chest"]]:
		var layer := TextureRect.new()
		layer.name = spec[0]
		layer.texture = W.texture(spec[1])
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if T.reduced_motion():
			continue
		var tween: Tween = layer.create_tween().set_loops()
		if spec[0] == "Chest":
			tween.tween_property(layer, "position:y", -T.px(6), 0.8).as_relative().set_trans(Tween.TRANS_SINE)
			tween.tween_property(layer, "position:y", T.px(6), 0.8).as_relative().set_trans(Tween.TRANS_SINE)
		else:
			tween.tween_property(layer, "modulate:a", 0.45, 1.1).set_trans(Tween.TRANS_SINE)
			tween.tween_property(layer, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)
	var title: Label = W.label(_body, "ONBOARD_READY_TITLE", 34.0, W.TEXT, 1.0)
	title.name = "ReadyTitle"
	W.label(_body, "ONBOARD_READY_BODY" if not _replay else "ONBOARD_REPLAY_DONE", 16.0, W.TEXT_SECONDARY)
	if not _replay:
		W.reward_card(_body)
	W.spring(_body, 0.4)
	_set_cta("ONBOARD_PLAY_FIRST" if not _replay else "ACTION_MENU")


func _select_speed(duration_ms: int) -> void:
	_selected_ms = RoundDuration.normalize(duration_ms)
	HapticService.pulse(18)
	FeedbackService.ui_click()
	_fill_speed_cards()


func _on_primary() -> void:
	HapticService.pulse(22)
	match _step:
		Step.WELCOME:
			if not _replay:
				OnlineService.track_analytics("onboarding", {"stage":"started"})
				OnlineService.track_analytics("onboarding", {"stage":"tutorial_started"})
			_goto(Step.TUTORIAL)
		Step.SPEED:
			SettingsService.set_round_duration(_selected_ms)
			_goto(Step.COMPLETE)
		Step.COMPLETE:
			_finish(true)


func _on_challenge_passed() -> void:
	_challenge_index += 1
	if _challenge_index >= CHALLENGES.size():
		if not _replay:
			OnlineService.track_analytics("onboarding", {"stage":"tutorial_completed"})
		_goto(Step.SPEED)
	else:
		_show_step()


func _goto(step: int) -> void:
	_step = step
	if step == Step.TUTORIAL:
		_challenge_index = 0
	_show_step()


func _skip_flow() -> void:
	_finish(false)


func _finish(launch_classic: bool) -> void:
	if _runner != null:
		_runner.dispose()
	var first_run: bool = not _replay and not SaveService.store.onboarding_complete
	if first_run and _step == Step.COMPLETE:
		SettingsService.grant_onboarding_reward()
	if first_run or not SaveService.store.onboarding_complete:
		SettingsService.complete_onboarding()
	if first_run and launch_classic:
		SaveService.store.suppress_ads_for_first_run = true
	SaveService.store.onboarding_step = 0
	SaveService.persist()
	if launch_classic and not _replay:
		SceneRouter.play(ModePresentation.configured_run(&"classic", SaveService.store.round_duration_ms, &"", 0))
	else:
		SceneRouter.menu()

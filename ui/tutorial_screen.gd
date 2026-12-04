extends SafeScreen

## OS-16 interactive onboarding: Welcome → live tutorial → speed → completion reward.

enum Step { WELCOME, TUTORIAL, SPEED, COMPLETE }

const STEPS: int = 4
const CHALLENGES: Array[Dictionary] = [
	{"id": &"odd_shape", "seed": 42, "title": "ONBOARD_CHALLENGE_TITLE", "body": "ONBOARD_CHALLENGE_SHAPE"},
	{"id": &"color_choice", "seed": 7, "title": "ONBOARD_CHALLENGE_TITLE", "body": "ONBOARD_CHALLENGE_COLOR"},
	{"id": &"tap_target", "seed": 3, "title": "ONBOARD_CHALLENGE_TITLE", "body": "ONBOARD_CHALLENGE_REACTION"},
]
const SPEEDS: Array[Dictionary] = [
	{"ms": 5000, "title": "ONBOARD_SPEED_RELAXED", "body": "ONBOARD_SPEED_RELAXED_BODY", "icon": &"accessibility"},
	{"ms": 3000, "title": "ONBOARD_SPEED_BALANCED", "body": "ONBOARD_SPEED_BALANCED_BODY", "icon": &"timer"},
	{"ms": 1000, "title": "ONBOARD_SPEED_EXTREME", "body": "ONBOARD_SPEED_EXTREME_BODY", "icon": &"play"},
]

var _step: int = Step.WELCOME
var _challenge_index: int = 0
var _selected_ms: int = 3000
var _replay: bool = false
var _step_label: Label
var _skip: Button
var _body: VBoxContainer
var _dots: HBoxContainer
var _primary: Button
var _runner: TutorialChallengeRunner


func _ready() -> void:
	super()
	_replay = SaveService.store.onboarding_complete
	_step = clampi(SaveService.store.onboarding_step, 0, STEPS - 1) if not _replay else Step.WELCOME
	_selected_ms = RoundDuration.normalize(SaveService.store.round_duration_ms)
	if _selected_ms not in [1000, 3000, 5000]:
		_selected_ms = 3000
	content.add_theme_constant_override("separation", DesignTokens.SPACING[4])
	var header := HBoxContainer.new()
	content.add_child(header)
	_step_label = Label.new()
	_step_label.add_theme_font_size_override("font_size", DesignTokens.BODY + 6)
	_step_label.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	header.add_child(_step_label)
	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(grow)
	_skip = Button.new()
	_skip.flat = true
	_skip.text = "SKIP"
	_skip.custom_minimum_size = Vector2(DesignTokens.TOUCH, DesignTokens.TOUCH * 0.7)
	_skip.add_theme_font_size_override("font_size", DesignTokens.HEADING - 4)
	_skip.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	_skip.pressed.connect(_skip_flow)
	header.add_child(_skip)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", DesignTokens.SPACING[4])
	content.add_child(_body)
	_primary = ArcadeButton.new()
	_primary.primary = true
	_primary.custom_minimum_size.y = DesignTokens.TOUCH
	_primary.pressed.connect(_on_primary)
	content.add_child(_primary)
	_dots = HBoxContainer.new()
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.add_theme_constant_override("separation", 12)
	content.add_child(_dots)
	for _index: int in STEPS:
		_dots.add_child(Panel.new())
	_show_step()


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


func _show_step() -> void:
	_step_label.text = "%02d / %02d" % [_step + 1, STEPS]
	_skip.visible = _step != Step.COMPLETE
	_primary.visible = _step != Step.TUTORIAL
	for index: int in _dots.get_child_count():
		var style := StyleBoxFlat.new()
		style.bg_color = DesignTokens.TEXT_PRIMARY if index == _step else Color(DesignTokens.TEXT_SECONDARY, 0.35)
		style.set_corner_radius_all(8)
		(_dots.get_child(index) as Panel).custom_minimum_size = Vector2(20, 20)
		(_dots.get_child(index) as Panel).add_theme_stylebox_override("panel", style)
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_runner = null
	if not _replay:
		SaveService.store.onboarding_step = _step
		SaveService.persist()
	match _step:
		Step.WELCOME: _build_welcome()
		Step.TUTORIAL: _build_tutorial()
		Step.SPEED: _build_speed()
		Step.COMPLETE: _build_complete()
	if not SettingsService.reduced_motion:
		_body.modulate.a = 0.0
		create_tween().tween_property(_body, "modulate:a", 1.0, 0.22)


func _build_welcome() -> void:
	OnboardingWidgets.expand(_body)
	OnboardingWidgets.art(_body, load("res://assets/branding/app_icon.svg") as Texture2D, Vector2(300, 300))
	var title := Label.new()
	title.text = "REFLEX RUSH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", DesignTokens.TITLE + 14)
	title.add_theme_color_override("font_color", DesignTokens.PRIMARY)
	_body.add_child(title)
	OnboardingWidgets.label(_body, "ONBOARD_WELCOME_SLOGAN", DesignTokens.TITLE - 4, DesignTokens.TEXT_PRIMARY)
	OnboardingWidgets.label(_body, "ONBOARD_WELCOME_BODY", DesignTokens.HEADING - 4, DesignTokens.TEXT_SECONDARY)
	OnboardingWidgets.expand(_body)
	_primary.text = "ONBOARD_START"


func _build_tutorial() -> void:
	_challenge_index = clampi(_challenge_index, 0, CHALLENGES.size() - 1)
	var challenge: Dictionary = CHALLENGES[_challenge_index]
	OnboardingWidgets.title_block(_body, String(challenge["title"]), String(challenge["body"]))
	_runner = TutorialChallengeRunner.new()
	_runner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_runner)
	_runner.challenge_passed.connect(_on_challenge_passed)
	_runner.play(challenge["id"], int(challenge["seed"]))


func _build_speed() -> void:
	OnboardingWidgets.title_block(_body, "ONBOARD_SPEED_TITLE", "ONBOARD_SPEED_BODY")
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", DesignTokens.SPACING[3])
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(list)
	for option: Dictionary in SPEEDS:
		list.add_child(OnboardingWidgets.speed_card(option, _selected_ms, _select_speed))
	_primary.text = "CONTINUE"


func _build_complete() -> void:
	OnboardingWidgets.expand(_body)
	OnboardingWidgets.art(_body, ArcadeIcons.texture(&"trophy"), Vector2(180, 180), DesignTokens.REWARD)
	OnboardingWidgets.title_block(_body, "ONBOARD_READY_TITLE", "ONBOARD_READY_BODY")
	if not _replay:
		OnboardingWidgets.reward_card(_body)
	OnboardingWidgets.expand(_body)
	_primary.text = "ONBOARD_PLAY_FIRST" if not _replay else "ACTION_MENU"


func _select_speed(duration_ms: int) -> void:
	_selected_ms = RoundDuration.normalize(duration_ms)
	HapticService.pulse(18)
	_show_step()


func _on_primary() -> void:
	HapticService.pulse(22)
	match _step:
		Step.WELCOME:
			_goto(Step.TUTORIAL)
		Step.SPEED:
			SettingsService.set_round_duration(_selected_ms)
			_goto(Step.COMPLETE)
		Step.COMPLETE:
			_finish(true)


func _on_challenge_passed() -> void:
	_challenge_index += 1
	if _challenge_index >= CHALLENGES.size():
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

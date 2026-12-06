class_name TutorialChallengeRunner
extends VBoxContainer

## Hosts one registry mini-game for onboarding: fixed seed, unlimited retries, and the engine's own instruction
## (e.g. "Tap GREEN") stays visible. The timer starts once the question has faded in (or on the first touch),
## and every answer gives immediate success/error feedback before advancing or remounting.

signal challenge_passed
signal challenge_failed
signal answered(success: bool)

const DEADLINE_MS: int = 5000
## The question fades in for 0.22 s; the clock starts only after it is fully visible.
const REVEAL_USEC: int = 600000
const RESULT_HOLD_SEC: float = 0.55

var _host: Control
var _meter: ProgressBar
var _hint: Label
var _game: BaseMiniGame
var _definition_id: StringName
var _seed: int
var _started: bool
var _deadline_usec: int = -1
var _elapsed_before_start: Callable = func() -> int: return 0
var _mounted_usec: int = 0
var _busy: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", ArenaPremiumTheme.px(10))
	_meter = _timer_bar()
	add_child(_meter)
	_host = PanelContainer.new()
	_host.name = "GameHost"
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.custom_minimum_size = Vector2(0, ArenaPremiumTheme.px(330))
	_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_host.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_host)
	_hint = Label.new()
	_hint.name = "Feedback"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = ArenaPremiumTheme.px(28)
	_hint.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(17))
	_hint.add_theme_color_override("font_color", OnboardingWidgets.TEXT_SECONDARY)
	_hint.text = "ONBOARD_TAP_BEFORE_TIME"
	add_child(_hint)
	set_process(false)


func _timer_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = "Timer"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = ArenaPremiumTheme.px(6)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#262D47")
	track.set_corner_radius_all(ArenaPremiumTheme.px(3))
	var fill := StyleBoxFlat.new()
	fill.bg_color = OnboardingWidgets.MINT
	fill.set_corner_radius_all(ArenaPremiumTheme.px(3))
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func play(definition_id: StringName, seed_value: int) -> void:
	_definition_id = definition_id
	_seed = seed_value
	_started = false
	_busy = false
	_deadline_usec = -1
	_mounted_usec = Time.get_ticks_usec()
	_meter.value = 1.0
	_clear_game()
	var definition: MiniGameDefinition = _lookup(definition_id)
	if definition == null or definition.scene == null:
		challenge_failed.emit()
		return
	_game = definition.scene.instantiate() as BaseMiniGame
	if _game == null:
		challenge_failed.emit()
		return
	var context := MiniGameContext.new(definition, 1, maxi(1, definition.minimum_difficulty), seed_value, DEADLINE_MS)
	context.bind_elapsed_clock(_read_elapsed)
	_game.configure(context)
	_game.reduced_motion = SettingsService.reduced_motion
	# Ignore GUI filter so tutorial_screen._input receives the touch (gameplay pattern).
	_game.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(_game)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _game.prepare() or not _game.is_challenge_valid():
		_clear_game()
		challenge_failed.emit()
		return
	_game.completed.connect(_on_completed, CONNECT_ONE_SHOT)
	_game.failed.connect(_on_failed, CONNECT_ONE_SHOT)
	# Active for input at once; the deadline starts after the reveal (or the first touch, if sooner).
	_game.start()
	call_deferred("_relayout_game")
	set_process(true)


func handles_viewport_point(viewport_point: Vector2) -> bool:
	if not is_instance_valid(_host) or _host.size.x <= 0.0 or _host.size.y <= 0.0:
		return false
	# Same transform path as gameplay_screen — raw event.position vs global_position
	# breaks under stretch/canvas transforms on device.
	return Rect2(Vector2.ZERO, _host.size).grow(8.0).has_point(
		TouchTarget.local_point(_host, viewport_point)
	)


func _relayout_game() -> void:
	if _game != null and _game.has_method("_layout"):
		_game.call("_layout")


func _process(_delta: float) -> void:
	if _busy:
		return
	if not _started:
		if Time.get_ticks_usec() - _mounted_usec >= REVEAL_USEC:
			_arm_timer()
		return
	var left: float = float(_deadline_usec - Time.get_ticks_usec()) / float(DEADLINE_MS * 1000)
	_meter.value = clampf(left, 0.0, 1.0)
	if left <= 0.0:
		_on_failed(&"timeout")


## The engine's instruction for the mounted challenge (its ChallengePrompt text), e.g. "Tap GREEN".
func instruction() -> String:
	if _game == null:
		return ""
	for node: Node in _game.find_children("*", "ChallengePrompt", true, false):
		return (node as Label).text
	return ""


## Target colour of a colour challenge (for the large preview), else transparent.
func target_color() -> Color:
	if _game is ChoiceGrid and _definition_id == &"color_choice":
		return ChoiceGrid.COLORS[(_game as ChoiceGrid).correct_index]
	return Color.TRANSPARENT


func handle_input(event: InputEvent) -> void:
	if _game == null or _busy:
		return
	_arm_timer()
	_game.submit_input(event)


func _arm_timer() -> void:
	if _started:
		return
	_started = true
	_deadline_usec = Time.get_ticks_usec() + DEADLINE_MS * 1000


func _on_completed(_result: Dictionary) -> void:
	if _busy:
		return
	_busy = true
	_show_result(true)
	FeedbackService.play(FeedbackEvent.Kind.PRACTICE_COMPLETE)
	answered.emit(true)
	await get_tree().create_timer(RESULT_HOLD_SEC).timeout
	if is_inside_tree():
		set_process(false)
		challenge_passed.emit()


func _on_failed(_reason: StringName) -> void:
	if _busy:
		return
	_busy = true
	_show_result(false)
	FeedbackService.play(FeedbackEvent.Kind.PRACTICE_MISS)
	answered.emit(false)
	await get_tree().create_timer(RESULT_HOLD_SEC).timeout
	if is_inside_tree():
		_retry()


func _show_result(success: bool) -> void:
	_hint.text = "ONBOARD_CORRECT" if success else "ONBOARD_TRY_AGAIN"
	_hint.add_theme_color_override("font_color", OnboardingWidgets.MINT if success else OnboardingWidgets.PINK)
	if not SettingsService.reduced_motion:
		_hint.pivot_offset = _hint.size * 0.5
		_hint.scale = Vector2.ONE * 1.25
		_hint.create_tween().tween_property(_hint, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT)


func _retry() -> void:
	# Controlled retry: remount the same seeded scenario without touching player stats.
	_hint.text = "ONBOARD_TAP_BEFORE_TIME"
	_hint.add_theme_color_override("font_color", OnboardingWidgets.TEXT_SECONDARY)
	play(_definition_id, _seed)


func _read_elapsed() -> int:
	if not _started or _deadline_usec < 0:
		return 0
	return maxi(0, DEADLINE_MS * 1000 - (_deadline_usec - Time.get_ticks_usec()))


func _clear_game() -> void:
	for child: Node in _host.get_children():
		_host.remove_child(child)
		child.queue_free()
	_game = null


func _lookup(definition_id: StringName) -> MiniGameDefinition:
	var rules := load("res://data/game_rules.tres") as GameRules
	if rules == null or rules.registry == null:
		return null
	for definition: MiniGameDefinition in rules.registry.definitions:
		if definition != null and definition.id == definition_id:
			return definition
	return null


func dispose() -> void:
	set_process(false)
	_clear_game()

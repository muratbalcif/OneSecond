class_name TutorialChallengeRunner
extends VBoxContainer

## Hosts one registry mini-game for onboarding: fixed seed, retry on miss, timer after first input.

signal challenge_passed
signal challenge_failed

const DEADLINE_MS: int = 5000

var _host: Control
var _meter: ProgressBar
var _hint: Label
var _game: BaseMiniGame
var _definition_id: StringName
var _seed: int
var _started: bool
var _deadline_usec: int = -1
var _elapsed_before_start: Callable = func() -> int: return 0


func _ready() -> void:
	add_theme_constant_override("separation", DesignTokens.SPACING[3])
	_meter = ProgressBar.new()
	_meter.min_value = 0.0
	_meter.max_value = 1.0
	_meter.value = 1.0
	_meter.show_percentage = false
	_meter.custom_minimum_size.y = 18
	_meter.modulate = DesignTokens.PRIMARY
	add_child(_meter)
	_host = PanelContainer.new()
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.custom_minimum_size = Vector2(0, 640)
	_host.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := StyleBoxFlat.new()
	panel.bg_color = DesignTokens.SURFACE
	panel.set_corner_radius_all(DesignTokens.CORNERS[3])
	panel.set_content_margin_all(16)
	_host.add_theme_stylebox_override("panel", panel)
	add_child(_host)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", DesignTokens.HEADING - 4)
	_hint.add_theme_color_override("font_color", DesignTokens.PRIMARY)
	_hint.text = "ONBOARD_TAP_BEFORE_TIME"
	add_child(_hint)
	set_process(false)


func play(definition_id: StringName, seed_value: int) -> void:
	_definition_id = definition_id
	_seed = seed_value
	_started = false
	_deadline_usec = -1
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
	_hide_builtin_prompt(_game)
	_game.completed.connect(_on_completed, CONNECT_ONE_SHOT)
	_game.failed.connect(_on_failed, CONNECT_ONE_SHOT)
	# Active for input, but the visual deadline waits for the first touch.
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
	if not _started or _deadline_usec < 0:
		return
	var left: float = float(_deadline_usec - Time.get_ticks_usec()) / float(DEADLINE_MS * 1000)
	_meter.value = clampf(left, 0.0, 1.0)
	if left <= 0.0:
		_retry()


func handle_input(event: InputEvent) -> void:
	if _game == null:
		return
	_arm_timer()
	_game.submit_input(event)


func _arm_timer() -> void:
	if _started:
		return
	_started = true
	_deadline_usec = Time.get_ticks_usec() + DEADLINE_MS * 1000
	HapticService.pulse(20)


func _on_completed(_result: Dictionary) -> void:
	set_process(false)
	HapticService.play_semantic(&"success", 1)
	challenge_passed.emit()


func _on_failed(_reason: StringName) -> void:
	_retry()


func _retry() -> void:
	set_process(false)
	HapticService.play_semantic(&"failure", 1)
	# Controlled retry: remount the same seeded scenario without touching player stats.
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


func _hide_builtin_prompt(game: Node) -> void:
	for child: Node in game.get_children():
		if child is Label or child is RichTextLabel:
			(child as CanvasItem).visible = false
		_hide_builtin_prompt(child)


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

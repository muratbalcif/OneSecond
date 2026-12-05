class_name PauseOverlay
extends Control

## OS-39 pause modal. Full-screen dim over the paused round (input blocked), a neon card with an overlapping
## pause badge, mode/level line, Score and Duration, mint Resume, Restart / Main Menu (with confirmation),
## and Sound / Vibration rows. Resume first counts 3-2-1 with the round still paused, then asks to resume.

signal resume_requested
signal restart_requested
signal menu_requested
signal sound_changed(enabled: bool)
signal haptics_changed(enabled: bool)

enum Action { NONE, RESTART, MENU }

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const DIM: Color = Color(0.02, 0.03, 0.08, 0.8)
const MODAL_FILL: Color = Color("#11162B")
const COUNT_FROM: int = 3

var resume_button: Button
var restart_button: Button
var menu_button: Button
var confirm_button: Button
var cancel_button: Button
var sound_row: PremiumToggleRow
var haptics_row: PremiumToggleRow
var _card: GradientCard
var _subtitle: Label
var _score_value: Label
var _duration_value: Label
var _question: Label
var _actions: VBoxContainer
var _secondary: BoxContainer
var _confirmation: VBoxContainer
var _countdown: Label
var _count_tween: Tween
var _count: int = 0
var _pending: Action = Action.NONE


func _ready() -> void:
	name = "PauseOverlay"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = GradientCard.new({"radius": T.GM_MODAL_RADIUS, "border_width": 1.6, "fill_a": MODAL_FILL,
		"fill_b": MODAL_FILL.darkened(0.1), "gradient_angle": 0.0, "border_a": T.GM_CYAN, "border_b": T.GM_PINK,
		"glow_color": Color(T.GM_PURPLE, 0.5), "glow_size": 10.0, "inner_glow": 0.25,
		"spot_a": Color(T.GM_PURPLE, 0.16), "spot_a_geo": Vector3(0.5, 0.0, 0.7)}, Vector4(20, 12, 20, 20))
	_card.name = "PauseModal"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_card)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", T.px(14))
	_card.content.add_child(body)

	var badge_slot := Control.new()
	badge_slot.custom_minimum_size.y = T.px(22)
	badge_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(badge_slot)
	var badge := PauseBadge.new()
	badge_slot.add_child(badge)
	var edge: float = T.px(56)
	badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	badge.offset_left = -edge * 0.5
	badge.offset_right = edge * 0.5
	badge.offset_top = -edge * 0.5 - T.px(12)
	badge.offset_bottom = badge.offset_top + edge

	var heading := VBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(2))
	body.add_child(heading)
	var title: Label = _centered(GameModesKit.text(self, "GM_GAME_PAUSED", "modal_title", T.GM_TEXT, 1.0))
	title.name = "Title"
	heading.add_child(title)
	_subtitle = _centered(GameModesKit.text(self, "", "secondary", T.GM_TEXT_SECONDARY, 0.4))
	_subtitle.name = "Subtitle"
	heading.add_child(_subtitle)

	_actions = VBoxContainer.new()
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.add_theme_constant_override("separation", T.px(12))
	body.add_child(_actions)
	_actions.add_child(_stats_card())
	resume_button = GameModesKit.primary_button("GM_RESUME", 60.0)
	resume_button.name = "ResumeButton"
	resume_button.pressed.connect(start_countdown)
	_actions.add_child(resume_button)
	_secondary = BoxContainer.new()
	_secondary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_secondary.add_theme_constant_override("separation", T.px(10))
	_actions.add_child(_secondary)
	restart_button = GameModesKit.secondary_button("GM_RESTART", &"restart")
	restart_button.name = "RestartButton"
	restart_button.pressed.connect(_ask.bind(Action.RESTART))
	_secondary.add_child(restart_button)
	menu_button = GameModesKit.secondary_button("GM_MAIN_MENU", &"home")
	menu_button.name = "MenuButton"
	menu_button.pressed.connect(_ask.bind(Action.MENU))
	_secondary.add_child(menu_button)
	_secondary.resized.connect(_fit_secondary)
	_actions.add_child(_settings_card())

	_confirmation = VBoxContainer.new()
	_confirmation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirmation.add_theme_constant_override("separation", T.px(12))
	body.add_child(_confirmation)
	_question = _centered(GameModesKit.text(self, "", "secondary_button", T.GM_TEXT, 0.5))
	_question.custom_minimum_size.y = T.px(64)
	_confirmation.add_child(_question)
	confirm_button = GameModesKit.primary_button("ACTION_CONFIRM", 56.0, "")
	confirm_button.pressed.connect(_commit)
	_confirmation.add_child(confirm_button)
	cancel_button = GameModesKit.secondary_button("ACTION_CANCEL", &"close")
	cancel_button.pressed.connect(cancel_confirmation)
	_confirmation.add_child(cancel_button)
	_confirmation.hide()

	_countdown = Label.new()
	_countdown.name = "ResumeCountdown"
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown.add_theme_font_size_override("font_size", T.px(120))
	_countdown.add_theme_font_override("font", T.font(self, 1.2))
	_countdown.add_theme_color_override("font_color", T.GM_MINT_LIGHT)
	_countdown.add_theme_color_override("font_outline_color", Color(T.GM_CYAN, 0.35))
	_countdown.add_theme_constant_override("outline_size", T.px(6))
	add_child(_countdown)
	_countdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_countdown.hide()
	resized.connect(_fit_width)
	_fit_width()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM)


## `subtitle` is the "Classic · Level 1" line; `duration_text` overrides the round duration (e.g. Zen).
func present(score: int, duration_ms: int, sound: bool, haptics: bool, subtitle: String = "",
		duration_text: String = "") -> void:
	_score_value.text = str(score)
	_duration_value.text = duration_text if not duration_text.is_empty() else tr(RoundDuration.label_key(duration_ms))
	_subtitle.text = subtitle
	_subtitle.visible = not subtitle.is_empty()
	sound_row.set_value(sound)
	haptics_row.set_value(haptics)
	if not visible:
		cancel_confirmation()
		_show_modal()
		show()
		_animate_in()
		resume_button.grab_focus()


func cancel_confirmation() -> void:
	_pending = Action.NONE
	_confirmation.hide()
	_actions.show()
	if is_visible_in_tree() and not is_counting():
		resume_button.grab_focus()


func has_confirmation() -> bool:
	return _pending != Action.NONE


func is_counting() -> bool:
	return _count > 0


## Resume: hide the card and count 3-2-1 while the round stays paused (no timer, no input), then resume.
func start_countdown() -> void:
	if is_counting():
		return
	_card.hide()
	_countdown.show()
	_count = COUNT_FROM
	_show_count()
	if _count_tween != null:
		_count_tween.kill()
	_count_tween = create_tween()
	for step: int in range(COUNT_FROM):
		_count_tween.tween_interval(1.0)
		_count_tween.tween_callback(_tick)


## Back during the countdown returns to the modal; the round never resumed.
func cancel_countdown() -> void:
	if _count_tween != null:
		_count_tween.kill()
	_count = 0
	_show_modal()


func _tick() -> void:
	_count -= 1
	if _count > 0:
		_show_count()
		return
	_show_modal()
	resume_requested.emit()


func _show_count() -> void:
	_countdown.text = str(_count)
	if T.reduced_motion():
		return
	_countdown.pivot_offset = _countdown.size * 0.5
	_countdown.scale = Vector2.ONE * 1.25
	_countdown.modulate.a = 0.0
	var pop: Tween = create_tween().set_parallel()
	pop.tween_property(_countdown, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_countdown, "modulate:a", 1.0, 0.15)


func _show_modal() -> void:
	_countdown.hide()
	_card.show()


## Modal fade + scale 0.95 -> 1 over 180 ms.
func _animate_in() -> void:
	if T.reduced_motion():
		return
	_card.modulate.a = 0.0
	_card.scale = Vector2.ONE * 0.95
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(_card, "modulate:a", 1.0, 0.18)
	tween.tween_property(_card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _ask(action: Action) -> void:
	_pending = action
	_question.text = "CONFIRM_RESTART_RUN" if action == Action.RESTART else "CONFIRM_LEAVE_RUN"
	_actions.hide()
	_confirmation.show()
	cancel_button.grab_focus()


func _commit() -> void:
	var action: Action = _pending
	cancel_confirmation()
	if action == Action.RESTART:
		restart_requested.emit()
	elif action == Action.MENU:
		menu_requested.emit()


## About 88% of the screen width, capped for tablets.
func _fit_width() -> void:
	_card.custom_minimum_size.x = minf(size.x * 0.88, T.px(400))


## Restart / Main Menu sit side by side unless a label would not fit (narrow phones, Turkish).
func _fit_secondary() -> void:
	var needed: float = 0.0
	for button: Control in [restart_button, menu_button]:
		needed = maxf(needed, (button.get_node("Face") as Control).get_combined_minimum_size().x + T.px(16))
	var vertical: bool = needed * 2.0 + T.px(10) > _secondary.size.x
	if _secondary.vertical != vertical:
		_secondary.vertical = vertical


func _stats_card() -> GradientCard:
	var card := GradientCard.new(T.gm_card(T.GM_BORDER.lightened(0.1), T.GM_BORDER, 0.0, 18.0), Vector4(8, 12, 8, 12))
	card.name = "PauseStats"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.content.add_child(row)
	_score_value = _stat(row, "rule_trophy", T.GM_GOLD, "GM_SCORE")
	var line := ColorRect.new()
	line.color = T.GM_BORDER
	line.custom_minimum_size.x = maxi(2, T.px(1))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	_duration_value = _stat(row, "rule_stopwatch", T.GM_CYAN, "GM_DURATION")
	return card


func _stat(row: HBoxContainer, glyph: String, tint: Color, key: String) -> Label:
	var cell := HBoxContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.add_theme_constant_override("separation", T.px(10))
	row.add_child(cell)
	var art: TextureRect = T.icon("", 26, tint)
	art.texture = T.gm_texture(glyph)
	cell.add_child(art)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	cell.add_child(column)
	var value: Label = GameModesKit.text(self, "0", "stat_value", T.GM_TEXT, 1.0)
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(value)
	var caption: Label = GameModesKit.text(self, key, "stat_label", T.GM_TEXT_SECONDARY)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	column.add_child(caption)
	return value


func _settings_card() -> GradientCard:
	var card := GradientCard.new(T.gm_card(T.GM_BORDER.lightened(0.1), T.GM_BORDER, 0.0, 18.0), Vector4(12, 4, 12, 4))
	card.name = "PauseSettings"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	card.content.add_child(column)
	sound_row = PremiumToggleRow.new("SETTINGS_SOUND", &"sound")
	sound_row.name = "SoundRow"
	sound_row.toggled.connect(func(value: bool) -> void: sound_changed.emit(value))
	column.add_child(sound_row)
	var line := ColorRect.new()
	line.color = Color(T.GM_BORDER, 0.8)
	line.custom_minimum_size.y = maxi(2, T.px(1))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(line)
	haptics_row = PremiumToggleRow.new("SETTINGS_HAPTICS", &"vibration")
	haptics_row.name = "VibrationRow"
	haptics_row.toggled.connect(func(value: bool) -> void: haptics_changed.emit(value))
	column.add_child(haptics_row)
	return card


func _centered(item: Label) -> Label:
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return item


## 56 px circular badge overlapping the modal's top edge: dark disc, cyan-to-purple ring, glow, cyan bars.
class PauseBadge:
	extends Control

	func _init() -> void:
		name = "PauseBadge"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var radius: float = size.x * 0.5
		for layer: int in range(4, 0, -1):
			draw_circle(center, radius + layer * radius * 0.08, Color(ArenaPremiumTheme.GM_PURPLE, 0.07))
		draw_circle(center, radius, Color("#161C38"))
		var ring: float = maxf(2.0, radius * 0.09)
		draw_arc(center, radius - ring * 0.5, PI * 0.5, PI * 1.5, 48, ArenaPremiumTheme.GM_CYAN, ring, true)
		draw_arc(center, radius - ring * 0.5, -PI * 0.5, PI * 0.5, 48, ArenaPremiumTheme.GM_NEON_PURPLE, ring, true)
		var bar := Vector2(radius * 0.2, radius * 0.72)
		var gap: float = radius * 0.14
		for x: float in [center.x - gap - bar.x, center.x + gap]:
			var box := StyleBoxFlat.new()
			box.bg_color = ArenaPremiumTheme.GM_CYAN
			box.set_corner_radius_all(int(bar.x * 0.4))
			box.anti_aliasing = true
			draw_style_box(box, Rect2(Vector2(x, center.y - bar.y * 0.5), bar))

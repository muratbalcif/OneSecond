class_name MatchSetupSheet
extends Control

## Reusable Match Setup bottom sheet: Quick Match, AI Battle and friend Duels pick difficulty and round time here.
## The server validates and locks the rules; this sheet only collects them. Ranked never opens it.

signal confirmed(rules: Dictionary)
signal closed

enum Kind { QUICK_MATCH, AI_BATTLE, DUEL }

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const BACKGROUND: Color = Color("#0C1022")
const SURFACE: Color = Color("#171B30")
const PRIMARY: Color = Color("#793CE5")
const ACCENT: Color = Color("#36DDE8")
const SELECTED: Color = Color("#AE83FF")
const TEXT: Color = Color("#F5F7FF")
const TEXT_2: Color = Color("#9CA8C5")
const LEVEL_COLORS: Dictionary[String, Color] = {
	"easy": Color("#34D399"), "normal": ACCENT, "hard": Color("#FBBF24"), "expert": Color("#F472B6"),
}
const TITLES: Dictionary[Kind, String] = {
	Kind.QUICK_MATCH: "MATCH_SETUP_QUICK_TITLE", Kind.AI_BATTLE: "MATCH_SETUP_AI_TITLE", Kind.DUEL: "MATCH_SETUP_DUEL_TITLE",
}
const ICONS: Dictionary[Kind, String] = { Kind.QUICK_MATCH: "mission_target", Kind.AI_BATTLE: "helmet_avatar", Kind.DUEL: "duel_swords" }
const ACTIONS: Dictionary[Kind, String] = {
	Kind.QUICK_MATCH: "MATCH_SETUP_FIND", Kind.AI_BATTLE: "MATCH_SETUP_START", Kind.DUEL: "MATCH_SETUP_INVITE",
}
const OPEN_SECONDS: float = 0.24
const DRAG_CLOSE: float = 140.0

## The last choice of this app run; a new sheet starts from it (defaults: Normal, 3 s).
static var _last: Dictionary = {}

var kind: Kind = Kind.QUICK_MATCH
var subtitle: String = ""
var rules: Dictionary = MatchRules.make()
var _dim: ColorRect
var _panel: PanelContainer
var _difficulty_cards: Dictionary[String, Button] = {}
var _duration_buttons: Dictionary[int, Button] = {}
var _summary: Label
var _action: Button
var _drag_from: float = -1.0
var _closing: bool = false


## Adds a sheet over `host` and opens it. Connect `confirmed` to continue the flow.
static func present(host: Node, match_kind: Kind, context: String = "") -> MatchSetupSheet:
	var sheet := MatchSetupSheet.new()
	sheet.kind = match_kind
	sheet.subtitle = context
	if not _last.is_empty():
		sheet.rules = _last.duplicate()
	host.add_child(sheet)
	return sheet


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.6)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	add_child(_dim)
	_panel = PanelContainer.new()
	_panel.name = "Sheet"
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.border_color = Color(SELECTED, 0.35)
	style.border_width_top = 2
	style.corner_radius_top_left = T.px(28)
	style.corner_radius_top_right = T.px(28)
	style.shadow_color = Color(PRIMARY, 0.35)
	style.shadow_size = T.px(14)
	style.content_margin_left = T.px(20)
	style.content_margin_right = T.px(20)
	style.content_margin_top = T.px(10)
	style.content_margin_bottom = T.px(20) + _safe_bottom()
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", T.px(14))
	_panel.add_child(body)
	_build_header(body)
	_build_difficulty(body)
	_build_duration(body)
	_summary = T.label(self, "", 14.0, TEXT_2)
	_summary.name = "Summary"
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(_summary)
	_action = Button.new()
	_action.name = "Confirm"
	_action.text = ACTIONS[kind]
	_action.icon = ArcadeIcons.texture(&"play")
	_action.expand_icon = true
	_action.add_theme_constant_override("icon_max_width", T.px(20))
	_action.custom_minimum_size.y = T.px(58)
	_action.add_theme_font_size_override("font_size", T.px(19))
	_action.add_theme_font_override("font", T.font(self, 0.7))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		_action.add_theme_stylebox_override(state, _box(PRIMARY.lightened(0.12 if state == "hover" else 0.0),
			SELECTED if state == "focus" else PRIMARY.lightened(0.25), 18, Color(PRIMARY, 0.55)))
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_action.add_theme_color_override(color, TEXT)
	_action.pressed.connect(_confirm)
	body.add_child(_action)
	_refresh()
	_open()


func _build_header(body: VBoxContainer) -> void:
	var handle_row := CenterContainer.new()
	handle_row.name = "Handle"
	handle_row.custom_minimum_size.y = T.px(18)
	handle_row.mouse_filter = Control.MOUSE_FILTER_STOP
	handle_row.gui_input.connect(_drag)
	var handle := Panel.new()
	handle.custom_minimum_size = Vector2(T.px(44), T.px(5))
	handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	handle.add_theme_stylebox_override("panel", _box(Color(TEXT_2, 0.45), Color.TRANSPARENT, 3))
	handle_row.add_child(handle)
	body.add_child(handle_row)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", T.px(12))
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.gui_input.connect(_drag)
	body.add_child(header)
	header.add_child(T.icon(ICONS[kind], 30.0, SELECTED))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(titles)
	var title := T.label(self, TITLES[kind], 22.0, TEXT, 0.8)
	title.name = "Title"
	titles.add_child(title)
	if not subtitle.is_empty():
		var context := T.label(self, subtitle, 14.0, TEXT_2)
		context.name = "Context"
		context.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		titles.add_child(context)
	var close_button := Button.new()
	close_button.name = "Close"
	close_button.icon = ArcadeIcons.texture(&"close")
	close_button.expand_icon = true
	close_button.accessibility_name = "OS33_CLOSE"
	close_button.custom_minimum_size = Vector2.ONE * T.px(48)
	close_button.add_theme_constant_override("icon_max_width", T.px(20))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		close_button.add_theme_stylebox_override(state, _box(SURFACE, Color(SELECTED, 0.5 if state == "focus" else 0.18), 14))
	close_button.pressed.connect(close)
	header.add_child(QuickHelpSheet.pre_match_button(self, true))
	header.add_child(close_button)


func _build_difficulty(body: VBoxContainer) -> void:
	body.add_child(_section("MATCH_SETUP_DIFFICULTY"))
	var grid := GridContainer.new()
	grid.name = "Difficulty"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", T.px(10))
	grid.add_theme_constant_override("v_separation", T.px(10))
	body.add_child(grid)
	for level: int in MatchRules.DIFFICULTIES.size():
		var difficulty: String = MatchRules.DIFFICULTIES[level]
		var card := Button.new()
		card.name = difficulty
		card.toggle_mode = true
		card.custom_minimum_size.y = T.px(64)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.accessibility_name = "MATCH_DIFFICULTY_" + difficulty.to_upper()
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = T.px(14)
		row.offset_right = -T.px(14)
		row.add_theme_constant_override("separation", T.px(10))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)
		var meter := DifficultyMeter.new()
		meter.level = level + 1
		meter.tint = LEVEL_COLORS[difficulty]
		meter.custom_minimum_size = Vector2(T.px(26), T.px(22))
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(meter)
		var name_label := T.label(self, "MATCH_DIFFICULTY_" + difficulty.to_upper(), 17.0, TEXT, 0.7)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_label)
		card.pressed.connect(_pick_difficulty.bind(difficulty))
		grid.add_child(card)
		_difficulty_cards[difficulty] = card


func _build_duration(body: VBoxContainer) -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", T.px(8))
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var timer := TextureRect.new()
	timer.texture = ArcadeIcons.texture(&"timer")
	timer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	timer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	timer.custom_minimum_size = Vector2.ONE * T.px(18)
	timer.modulate = ACCENT
	timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(timer)
	heading.add_child(_section("MATCH_SETUP_DURATION"))
	body.add_child(heading)
	var row := HBoxContainer.new()
	row.name = "Duration"
	row.add_theme_constant_override("separation", T.px(8))
	body.add_child(row)
	for duration: int in MatchRules.DURATIONS_MS:
		var button := Button.new()
		button.name = "d%d" % duration
		button.toggle_mode = true
		@warning_ignore("integer_division")
		button.text = TranslationServer.translate("MATCH_SETUP_SECONDS") % (duration / 1000)
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = T.px(50)
		button.add_theme_font_size_override("font_size", T.px(17))
		button.pressed.connect(_pick_duration.bind(duration))
		row.add_child(button)
		_duration_buttons[duration] = button


func _section(key: String) -> Label:
	var item := T.label(self, key, 13.0, TEXT_2, 0.6)
	item.uppercase = true
	return item


func _pick_difficulty(difficulty: String) -> void:
	rules["difficulty"] = difficulty
	_refresh()


func _pick_duration(duration: int) -> void:
	rules["round_duration_ms"] = duration
	_refresh()


func _refresh() -> void:
	for difficulty: String in _difficulty_cards:
		var on: bool = difficulty == rules["difficulty"]
		_style_choice(_difficulty_cards[difficulty], on, 16)
	for duration: int in _duration_buttons:
		_style_choice(_duration_buttons[duration], duration == int(rules["round_duration_ms"]), 14)
	_summary.text = MatchRules.summary(rules)


func _style_choice(button: Button, on: bool, radius: int) -> void:
	button.set_pressed_no_signal(on)
	var fill: Color = SURFACE.lerp(PRIMARY, 0.28) if on else SURFACE
	var border: Color = SELECTED if on else Color(TEXT_2, 0.16)
	var glow: Color = Color(SELECTED, 0.4) if on else Color.TRANSPARENT
	for state: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		button.add_theme_stylebox_override(state, _box(fill.lightened(0.05 if state == "hover" else 0.0), border, radius, glow))
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color, TEXT if on else TEXT_2)


func _box(fill: Color, border: Color, radius: int, glow: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(2 if border.a > 0.0 else 0)
	box.set_corner_radius_all(T.px(radius))
	box.anti_aliasing = true
	if glow.a > 0.0:
		box.shadow_color = glow
		box.shadow_size = T.px(8)
	return box


func _confirm() -> void:
	if _closing:
		return
	_last = rules.duplicate()
	var chosen: Dictionary = rules.duplicate()
	_dismiss()
	confirmed.emit(chosen)


func close() -> void:
	if _closing:
		return
	_dismiss()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not _closing and (event.is_action_pressed("ui_cancel") \
			or (event is InputEventKey and event.pressed and event.keycode == KEY_BACK)):
		get_viewport().set_input_as_handled()
		close()


## Drag the handle or header down past the threshold to dismiss.
func _drag(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed:
			_drag_from = event.position.y
		elif _drag_from >= 0.0:
			var moved: float = _panel.position.y - _rest_y()
			_drag_from = -1.0
			if moved > T.px(DRAG_CLOSE):
				close()
			else:
				_panel.position.y = _rest_y()
	elif (event is InputEventScreenDrag or event is InputEventMouseMotion) and _drag_from >= 0.0:
		_panel.position.y = maxf(_rest_y(), _panel.position.y + event.relative.y)


func _rest_y() -> float:
	return size.y - _panel.size.y


func _open() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var rest: float = _rest_y()
	if SettingsService.reduced_motion:
		_panel.position.y = rest
		return
	_dim.modulate.a = 0.0
	_panel.position.y = size.y
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_dim, "modulate:a", 1.0, OPEN_SECONDS)
	tween.tween_property(_panel, "position:y", rest, OPEN_SECONDS)


func _dismiss() -> void:
	_closing = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if SettingsService.reduced_motion:
		queue_free()
		return
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_property(_dim, "modulate:a", 0.0, OPEN_SECONDS * 0.8)
	tween.tween_property(_panel, "position:y", size.y, OPEN_SECONDS * 0.8)
	tween.chain().tween_callback(queue_free)


func _safe_bottom() -> int:
	var screen: Vector2i = DisplayServer.screen_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var window: Vector2 = get_viewport_rect().size
	if screen.y <= 0 or safe.size.y <= 0:
		return 0
	return roundi(maxi(0, screen.y - safe.end.y) * window.y / screen.y)


## Four rising bars, `level` of them lit: a language-free difficulty icon.
class DifficultyMeter extends Control:
	var level: int = 1
	var tint: Color = Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var gap: float = size.x * 0.08
		var width: float = (size.x - gap * 3.0) / 4.0
		for index: int in 4:
			var height: float = size.y * (0.35 + 0.65 * index / 3.0)
			var rect := Rect2(Vector2(index * (width + gap), size.y - height), Vector2(width, height))
			draw_rect(rect, tint if index < level else Color(tint, 0.22))

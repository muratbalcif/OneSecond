extends SafeScreen

## OS-37 AI Battle: hero, three facts, five difficulty rows and Start Battle (reference "AI BATTLE" screen).
## Works offline with the local engine; online it opens a server bot session so stats are kept server-side
## too. Never ranked: no RP, season, PvP win or leaderboard is touched by an AI battle.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const UI = preload("res://ui/competition/ai_battle_ui.gd")
const MAX_CONTENT_WIDTH: float = 1180.0
const GLOW_ROOM: float = 5.0

## API seam: defaults to OnlineService.call_api; tests pass a fake with the same signature.
var api: Callable
var store: AiBattleStore
var selected: String = "normal"
var _body: VBoxContainer
var _scroll: ScrollContainer
var _rows: Dictionary = {}
var _status: Label
var _starting: bool


func _ready() -> void:
	super()
	if not api.is_valid():
		api = OnlineService.call_api
	if store == null:
		store = AiBattleStore.new()
	var backdrop := PremiumBackdrop.new(&"arena")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(6))
	_header()
	_scroll = ScrollContainer.new()
	_scroll.name = "AiBattleScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	content.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.name = "GlowRoom"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.name = "AiBattleBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(9))
	pad.add_child(_body)
	_scroll.resized.connect(_fit_width.bind(pad))
	selected = recommended(store)
	_build()


## Adaptive pick from player level and recent AI results; the player can always choose another.
static func recommended(source: AiBattleStore) -> String:
	if int(source.data["played"]) > 0 and not OnlineService.enabled("FEATURE_AI_ADAPTIVE_DIFFICULTY"):
		return str(source.data["last_difficulty"])
	var level: int = 1
	if ProgressionService.progression != null:
		level = int(ProgressionService.progression.level())
	var played: int = int(source.data["played"])
	var rate: float = float(source.data["wins"]) / played if played > 0 else -1.0
	return AiBots.adaptive(level, -1.0, 0.5 + rate * 0.5 if rate >= 0.0 else -1.0, source.data["recent"])


func _fit_width(pad: MarginContainer) -> void:
	var side: int = T.px(GLOW_ROOM) + int(maxf(0.0, _scroll.size.x - MAX_CONTENT_WIDTH) * 0.5)
	pad.add_theme_constant_override("margin_left", side)
	pad.add_theme_constant_override("margin_right", side)
	pad.add_theme_constant_override("margin_top", T.px(GLOW_ROOM))
	pad.add_theme_constant_override("margin_bottom", T.px(GLOW_ROOM))


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	var edge: int = T.px(T.PAD_H - GLOW_ROOM)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", T.px(8) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", T.px(6) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func handle_back() -> void:
	SceneRouter.competition()


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(Color("#090A11") if SettingsService.high_contrast else UI.BG)


func _header() -> void:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.custom_minimum_size.y = T.px(48)
	row.add_theme_constant_override("separation", T.px(6))
	content.add_child(row)
	row.add_child(ProfileView.circle_button("Back", ArcadeIcons.texture(&"back"), "ACTION_BACK", handle_back, 17,
		Color("#141933", 0.9), Color("#4F7BFF")))
	var center := HBoxContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", T.px(6))
	row.add_child(center)
	center.add_child(IllustratedIcon.new("hero_robot", 34, {}, 1.2))
	var title := T.label(row, "OS37_AI_BATTLE_TITLE", 23.0, UI.TEXT, 1.0)
	title.name = "Title"
	title.add_theme_font_override("font", T.font(row, 1.0, true))
	center.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = T.px(T.TOUCH_MIN)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)


func _build() -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_rows.clear()
	_hero()
	_facts()
	var section := T.label(_body, "OS37_SELECT_DIFFICULTY", 15.0, UI.TEXT, 1.0)
	section.name = "SectionTitle"
	section.add_theme_font_override("font", T.font(_body, 1.0, true))
	_body.add_child(section)
	if not UI.available(store):
		_body.add_child(CompetitionPremium.notice("Unavailable", "hero_robot", "OS37_UNAVAILABLE_TITLE",
			"OS37_UNAVAILABLE_BODY", []))
		return
	for difficulty: String in AiBots.DIFFICULTIES:
		_body.add_child(_difficulty_row(difficulty))
	_status = T.label(_body, "", 12.0, UI.TEXT_2)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	_body.add_child(_status)
	var start := HomeView.premium_play("OS37_START_BATTLE", 60, Color("#5EF2FF"), Color("#18C6E0"))
	start.name = "StartBattle"
	start.pressed.connect(start_battle)
	_body.add_child(start)


func _hero() -> void:
	var card := GradientCard.new({"radius": 18.0, "border_width": 1.3, "fill_a": Color("#2A1A6E"), "fill_b": UI.BG,
		"gradient_angle": 0.3, "border_a": Color("#5B6BFF"), "border_b": UI.PURPLE, "glow_color": Color(UI.PURPLE, 0.4),
		"glow_size": 8.0, "spot_a": Color(UI.CYAN, 0.18), "spot_a_geo": Vector3(0.9, 0.2, 0.6),
		"spot_b": Color("#B24BFF", 0.3), "spot_b_geo": Vector3(0.8, 0.9, 0.5), "rays": 0.06, "inner_glow": 0.3},
		Vector4(16, 10, 4, 10))
	card.name = "Hero"
	card.custom_minimum_size.y = T.px(120)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.content.add_child(row)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", T.px(4))
	row.add_child(text)
	var title := T.label(card, "OS37_HERO_TITLE", 24.0, UI.TEXT, 1.0)
	title.name = "HeroTitle"
	title.add_theme_font_override("font", T.font(card, 1.0, true))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(title)
	var body := T.label(card, "OS37_HERO_BODY", 12.5, Color("#D5DAEA"))
	body.name = "HeroBody"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(body)
	var art := IllustratedIcon.new("hero_robot", 112, {}, 1.25)
	art.name = "HeroRobot"
	row.add_child(art)
	art.ready.connect(art.pulse)
	_body.add_child(card)


func _facts() -> void:
	var row := HBoxContainer.new()
	row.name = "Facts"
	row.add_theme_constant_override("separation", T.px(8))
	_body.add_child(row)
	var offline_key: String = "OS37_FACT_OFFLINE"
	for fact: Array in [["ic_swords", str(AiBots.ROUNDS), "OS37_FACT_ROUNDS", UI.CYAN, true],
			["ic_users", "OS37_FACT_1V1", "OS37_FACT_BATTLE", Color("#8B7BFF"), false],
			["ic_wifi", "OS37_FACT_OFFLINE_TITLE", offline_key, Color("#F472B6"), false]]:
		var card := GradientCard.new({"radius": 12.0, "border_width": 1.1, "fill_a": UI.SURFACE_2, "fill_b": UI.SURFACE,
			"gradient_angle": 1.0, "border_a": Color(fact[3], 0.85), "border_b": Color(fact[3], 0.45),
			"glow_color": Color(fact[3], 0.18), "glow_size": 3.0, "inner_glow": 0.15}, Vector4(8, 6, 6, 6))
		card.name = "Fact_" + str(fact[2])
		card.custom_minimum_size.y = T.px(52)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inner := HBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", T.px(6))
		card.content.add_child(inner)
		inner.add_child(T.icon(str(fact[0]), 24))
		var copy := VBoxContainer.new()
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.add_theme_constant_override("separation", 0)
		inner.add_child(copy)
		var value := T.label(card, str(fact[1]), 15.0, UI.TEXT, 1.0)
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		copy.add_child(value)
		var caption := T.label(card, str(fact[2]), 11.0, UI.TEXT_2)
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		copy.add_child(caption)
		row.add_child(card)


func _row_params(difficulty: String, chosen: bool) -> Dictionary:
	var accent: Color = UI.color(difficulty)
	return {"radius": 13.0, "border_width": 2.2 if chosen else 1.1,
		"fill_a": accent.darkened(0.62) if not chosen else Color("#0E3A4A"), "fill_b": UI.SURFACE,
		"gradient_angle": 0.0, "border_a": UI.CYAN if chosen else Color(accent, 0.75),
		"border_b": UI.CYAN if chosen else Color(accent, 0.35),
		"glow_color": Color(UI.CYAN, 0.5) if chosen else Color(accent, 0.12), "glow_size": 7.0 if chosen else 2.0,
		"inner_glow": 0.3 if chosen else 0.12, "spot_a": Color(accent, 0.22), "spot_a_geo": Vector3(0.05, 0.5, 0.45)}


func _difficulty_row(difficulty: String) -> GradientCard:
	var accent: Color = UI.color(difficulty)
	var chosen: bool = difficulty == selected
	var card := GradientCard.new(_row_params(difficulty, chosen), Vector4(10, 4, 10, 4))
	card.name = "Difficulty_" + difficulty
	card.custom_minimum_size.y = T.px(56)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(row)
	row.add_child(T.icon(str(UI.ICONS[difficulty]), 30))
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_stretch_ratio = 0.9
	names.add_theme_constant_override("separation", 0)
	row.add_child(names)
	var title := T.label(card, UI.difficulty_key(difficulty), 18.0, accent, 1.0)
	title.name = "DifficultyName"
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(title)
	var bot := T.label(card, UI.bot_name(difficulty), 12.0, UI.TEXT_2)
	bot.name = "BotName"
	bot.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	names.add_child(bot)
	var art := IllustratedIcon.new(str(UI.ART[difficulty]), 54, {}, 1.04)
	art.name = "BotArt"
	row.add_child(art)
	var stats := VBoxContainer.new()
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.size_flags_stretch_ratio = 1.05
	stats.add_theme_constant_override("separation", T.px(3))
	row.add_child(stats)
	for stat: Array in [["ic_timer", UI.reaction_text(difficulty), "ReactionRange"],
			["ic_bars", UI.accuracy_text(difficulty), "AccuracyRange"]]:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", T.px(5))
		line.add_child(T.icon(str(stat[0]), 13))
		var value := T.label(card, str(stat[1]), 11.5, UI.TEXT, 0.5)
		value.name = str(stat[2])
		value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		line.add_child(value)
		stats.add_child(line)
	var check := PanelContainer.new()
	check.name = "Check"
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.custom_minimum_size = Vector2.ONE * T.px(24)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dot := StyleBoxFlat.new()
	dot.bg_color = UI.CYAN
	dot.set_corner_radius_all(T.px(12))
	dot.shadow_color = Color(UI.CYAN, 0.5)
	dot.shadow_size = T.px(4)
	check.add_theme_stylebox_override("panel", dot)
	check.add_child(T.icon("ic_check", 16))
	check.modulate.a = 1.0 if chosen else 0.0
	row.add_child(check)
	card.make_pressable(UI.difficulty_key(difficulty), 13.0)
	card.pressed.connect(select.bind(difficulty))
	_rows[difficulty] = card
	return card


func select(difficulty: String) -> void:
	if difficulty not in AiBots.DIFFICULTIES:
		return
	selected = difficulty
	for id: String in _rows:
		var card: GradientCard = _rows[id]
		card.surface.apply(_row_params(id, id == selected))
		(card.find_child("Check", true, false) as Control).modulate.a = 1.0 if id == selected else 0.0


## Online + signed in: server bot session (seeded, stats and capped XP kept server-side).
## Offline, signed out or server error: a purely local battle with a device seed.
func start_battle() -> void:
	if _starting:
		return
	_starting = true
	var difficulty: String = selected
	if OnlineService.enabled("FEATURE_AI_BATTLE") and not OnlineService.player.is_empty():
		_show_status("OS37_PREPARING")
	var ticket: RankedTicket = await UI.open_battle(difficulty, api)
	if not is_inside_tree():
		return
	store.data["last_difficulty"] = difficulty
	store.save()
	_starting = false
	SceneRouter.ai_match(ticket)


func _show_status(key: String) -> void:
	if _status != null:
		_status.text = key
		_status.visible = true

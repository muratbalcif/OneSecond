extends SafeScreen

## OS46 Game Library: every registered, enabled mini-game as a compact card with search, category, difficulty,
## favourite and recently played filters. Long lists open one page at a time.
## A card opens a detail sheet (objective, example, difficulty, common mistake) with a tier picker and Practice.
## Counts are read from the registry; nothing is hardcoded.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const TIER_KEYS: Array[String] = ["MATCH_DIFFICULTY_EASY", "MATCH_DIFFICULTY_NORMAL", "MATCH_DIFFICULTY_HARD", "MATCH_DIFFICULTY_EXPERT"]

const PAGE: int = 24
const FAMILY_MARKS: Dictionary = {&"reflex": 0, &"memory": 6, &"attention": 3, &"logic": 7, &"math": 5, &"spatial": 1, &"language": 9, &"coordination": 4}
const FAMILY_COLORS: Dictionary = {&"reflex": Color("#36DDE8"), &"memory": Color("#AE83FF"), &"attention": Color("#25E8B5"),
	&"logic": Color("#6C9DFF"), &"math": Color("#FCD34D"), &"spatial": Color("#F28BD8"), &"language": Color("#FF9F6B"), &"coordination": Color("#8BE36B")}

var registry: MiniGameRegistry
var _shown: int = PAGE
var _more: Button
var _recent: Array[StringName] = []
var _favorites: Array[StringName] = []
var _recommended: Array[StringName] = []
var filter: StringName = &"all"
var query: String = ""
var tier: int = 1
var _grid: GridContainer
var _count: Label
var _empty: Label
var _chips: Dictionary = {}
var _detail: Control
var _detail_game: MiniGameDefinition


func _ready() -> void:
	super()
	registry = (load("res://data/game_rules.tres") as GameRules).registry
	_recent = RotationHistory.new(SaveService.store.rotation_payload()).recent_games(PAGE)
	_favorites = SaveService.store.favorite_games()
	_recommended = PlayLevel.recommended(registry, PlayLevel.for_duration(SaveService.store.round_duration_ms))
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(T.GM_PAD_H) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", T.px(12))
	page.add_child(column)
	column.add_child(_header())
	var search := LineEdit.new()
	search.name = "Search"
	search.placeholder_text = "LIBRARY_SEARCH"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = T.px(48)
	search.text_changed.connect(func(text: String) -> void:
		query = text
		_shown = PAGE
		_rebuild())
	column.add_child(search)
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.follow_focus = true
	strip.custom_minimum_size.y = T.px(44)
	var chips := HBoxContainer.new()
	chips.name = "Filters"
	chips.add_theme_constant_override("separation", T.px(6))
	strip.add_child(chips)
	var group := ButtonGroup.new()
	for key: StringName in GameCatalog.FILTERS:
		if key == &"recommended" and _recommended.is_empty():
			continue # Medium plays the even mix and prefers no game.
		var chip := Button.new()
		chip.name = String(key)
		chip.text = "LIBRARY_" + String(key).to_upper()
		chip.toggle_mode = true
		chip.button_group = group
		chip.button_pressed = key == filter
		chip.custom_minimum_size = Vector2(T.px(48), T.px(44))
		chip.add_theme_stylebox_override("normal", _style(T.GM_SURFACE, T.GM_BORDER, 22))
		chip.add_theme_stylebox_override("pressed", _style(T.GM_PURPLE, T.GM_CYAN, 22))
		chip.add_theme_stylebox_override("hover", _style(T.GM_ELEVATED, T.GM_BORDER, 22))
		chip.pressed.connect(func() -> void:
			filter = key
			_shown = PAGE
			_rebuild())
		_chips[key] = chip
		chips.add_child(chip)
	column.add_child(strip)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_grid = GridContainer.new()
	_grid.name = "Games"
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", T.px(10))
	_grid.add_theme_constant_override("v_separation", T.px(10))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", T.px(10))
	scroll.add_child(list)
	list.add_child(_grid)
	_more = Button.new()
	_more.name = "More"
	_more.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_more.custom_minimum_size.y = T.px(48)
	_more.add_theme_stylebox_override("normal", _style(T.GM_SURFACE, T.GM_BORDER, 18))
	_more.pressed.connect(func() -> void:
		_shown += PAGE
		_rebuild())
	list.add_child(_more)
	_empty = GameModesKit.text(self, "LIBRARY_EMPTY", "description", T.GM_TEXT_SECONDARY)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_empty)
	_rebuild()


func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.add_child(GameModesKit.back_button(SceneRouter.modes, "ACTION_BACK"))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	var title: Label = GameModesKit.text(self, "LIBRARY_TITLE", "screen_title", T.GM_TEXT, 1.1)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titles.add_child(title)
	_count = GameModesKit.text(self, "", "description", T.GM_TEXT_SECONDARY)
	_count.name = "Count"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	titles.add_child(_count)
	row.add_child(titles)
	var balance := Control.new()
	balance.custom_minimum_size.x = T.px(48)
	row.add_child(balance)
	return row


func visible_games() -> Array[MiniGameDefinition]:
	var games: Array[MiniGameDefinition] = []
	var chosen: Dictionary = {&"recommended": _recommended, &"favorites": _favorites, &"recent": _recent}
	for definition: MiniGameDefinition in registry.definitions:
		if definition == null or not definition.is_valid():
			continue
		if filter in chosen:
			if definition.enabled and definition.id in chosen[filter] and GameCatalog.matches_query(definition, query):
				games.append(definition)
		elif GameCatalog.matches(definition, filter, query):
			games.append(definition)
	if filter in [&"favorites", &"recent"]:
		var order: Array = chosen[filter]
		games.sort_custom(func(a: MiniGameDefinition, b: MiniGameDefinition) -> bool: return order.find(a.id) < order.find(b.id))
	return games


func _rebuild() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var games: Array[MiniGameDefinition] = visible_games()
	for definition: MiniGameDefinition in games.slice(0, _shown):
		_grid.add_child(_card(definition))
	_count.text = tr("LIBRARY_COUNT") % games.size()
	_more.visible = games.size() > _shown
	_more.text = tr("LIBRARY_MORE") % mini(PAGE, games.size() - _shown)
	_empty.visible = games.is_empty()
	_empty.text = "LIBRARY_EMPTY_" + String(filter).to_upper() if filter in [&"favorites", &"recent"] and query.is_empty() else "LIBRARY_EMPTY"


func _card(definition: MiniGameDefinition) -> Button:
	var card := Button.new()
	card.name = String(definition.id)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = T.px(76)
	card.clip_text = true
	card.accessibility_name = GameCatalog.title_key(definition.id)
	card.add_theme_stylebox_override("normal", _style(T.GM_SURFACE, T.GM_BORDER, 18))
	card.add_theme_stylebox_override("hover", _style(T.GM_ELEVATED, T.GM_CYAN, 18))
	card.add_theme_stylebox_override("pressed", _style(T.GM_ELEVATED, T.GM_PURPLE, 18))
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, T.px(10))
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(body)
	var name_label: Label = GameModesKit.text(self, GameCatalog.title_key(definition.id), "description", T.GM_TEXT, 0.7)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF # A wrapping label that also trims asks for no height.
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(name_label)
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", T.px(8))
	footer.add_child(_family_icon(definition.family_id()))
	var meter: HBoxContainer = _meter(definition.minimum_difficulty)
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(meter)
	body.add_child(footer)
	card.pressed.connect(open_detail.bind(definition))
	return card


func _family_icon(family: StringName) -> Control:
	var icon := Control.new()
	icon.name = "Family"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * T.px(16)
	icon.draw.connect(func() -> void:
		ProceduralShapeRenderer.draw_mark(icon, FAMILY_MARKS[family], icon.size * 0.5, T.px(7), FAMILY_COLORS[family]))
	return icon


## Unlock level shown as five bars: advanced games light more of them.
func _meter(unlock: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Difficulty"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(3))
	for index: int in 5:
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.custom_minimum_size = Vector2(T.px(12), T.px(5))
		bar.color = T.GM_CYAN if index < unlock else T.GM_BORDER
		row.add_child(bar)
	return row


func open_detail(definition: MiniGameDefinition) -> void:
	close_detail()
	_detail_game = definition
	_detail = Control.new()
	_detail.name = "Detail"
	_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_detail)
	var dim := ColorRect.new()
	dim.color = Color("#0C1022C8")
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close_detail())
	_detail.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color("#171B30"), T.GM_BORDER, 26, 18))
	_detail.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -maxf(T.px(8), get_viewport_rect().size.y - DisplayServer.get_display_safe_area().end.y)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", T.px(8))
	panel.add_child(body)
	var example: Array = QuickHelpSheet.patterns(definition.category, definition.id)
	body.add_child(GameModesKit.text(self, GameCatalog.title_key(definition.id), "card_title", T.GM_TEXT, 0.8))
	var objective: Label = GameModesKit.text(self, _objective(definition, example), "description", T.GM_TEXT)
	objective.name = "Objective"
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(objective)
	var picture: Label = GameModesKit.text(self, str(example[1]), "card_title", T.GM_CYAN)
	picture.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picture.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(picture)
	var facts: Array[String] = ["LIBRARY_" + String(definition.family_id()).to_upper()]
	facts.append_array(GameCatalog.accessibility_notes(definition))
	facts.assign(facts.map(func(key: String) -> String: return tr(key)))
	@warning_ignore("integer_division")
	var from: int = definition.minimum_duration_ms / 1000
	@warning_ignore("integer_division")
	var hard: int = definition.hard_minimum_duration_ms / 1000
	facts.append(tr("LIBRARY_DURATION_HARD") % [from, hard] if hard > from else tr("LIBRARY_DURATION") % from)
	var about: Label = GameModesKit.text(self, "  ·  ".join(facts), "secondary", T.GM_TEXT)
	about.name = "About"
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(about)
	for key: String in ["LIBRARY_TIERS", "LIBRARY_MISTAKE"]:
		var line: Label = GameModesKit.text(self, key, "secondary", T.GM_TEXT_SECONDARY)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(line)
	var unlock: Label = GameModesKit.text(self, tr("LIBRARY_UNLOCK") % definition.minimum_difficulty, "secondary", T.GM_TEXT_MUTED)
	unlock.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(unlock)
	var tiers := HBoxContainer.new()
	tiers.name = "Tiers"
	tiers.add_theme_constant_override("separation", T.px(6))
	var group := ButtonGroup.new()
	for index: int in 4:
		var option := Button.new()
		option.name = "Tier%d" % index
		option.text = TIER_KEYS[index]
		option.toggle_mode = true
		option.button_group = group
		option.button_pressed = index == tier
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option.custom_minimum_size.y = T.px(48)
		option.clip_text = true
		option.add_theme_stylebox_override("normal", _style(T.GM_SURFACE, T.GM_BORDER, 14))
		option.add_theme_stylebox_override("pressed", _style(T.GM_PURPLE, T.GM_CYAN, 14))
		option.pressed.connect(func() -> void: tier = index)
		tiers.add_child(option)
	body.add_child(tiers)
	var practice: Button = GameModesKit.primary_button("LIBRARY_PRACTICE")
	practice.name = "Practice"
	practice.pressed.connect(func() -> void: SceneRouter.practice(definition.id, tier))
	body.add_child(practice)
	var favorite := Button.new()
	favorite.name = "Favorite"
	favorite.custom_minimum_size.y = T.px(48)
	favorite.text = "LIBRARY_FAVORITE_REMOVE" if definition.id in _favorites else "LIBRARY_FAVORITE_ADD"
	favorite.add_theme_stylebox_override("normal", _style(T.GM_SURFACE, T.GM_BORDER, 14))
	favorite.pressed.connect(func() -> void:
		SaveService.store.set_favorite_game(definition.id, definition.id not in _favorites)
		SaveService.persist()
		_favorites = SaveService.store.favorite_games()
		favorite.text = "LIBRARY_FAVORITE_REMOVE" if definition.id in _favorites else "LIBRARY_FAVORITE_ADD"
		if filter == &"favorites":
			_rebuild())
	body.add_child(favorite)
	var close := Button.new()
	close.name = "Close"
	close.text = "OS33_CLOSE"
	close.flat = true
	close.custom_minimum_size.y = T.px(48)
	close.pressed.connect(close_detail)
	body.add_child(close)
	practice.grab_focus.call_deferred()


func _objective(definition: MiniGameDefinition, example: Array) -> String:
	var text: String = tr(str(example[0]))
	# Prompts with placeholders (colour/shape rules) fall back to the generic help line.
	return text if not text.contains("%") else tr(QuickHelpSheet.patterns(definition.category, &"")[0])


func close_detail() -> void:
	if is_instance_valid(_detail):
		_detail.queue_free()
	_detail = null
	_detail_game = null


func _unhandled_input(event: InputEvent) -> void:
	if _detail != null and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_detail()


func _style(fill: Color, border: Color, radius: float, padding: float = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(maxi(1, T.px(1)))
	style.set_corner_radius_all(T.px(radius))
	style.set_content_margin_all(T.px(padding))
	return style

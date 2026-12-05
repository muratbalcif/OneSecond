extends SafeScreen

## OS-39 Mode Detail: floating hero, title, three rule cards, Round Duration, real stats and a mint Play CTA.
## Configuration, validation and the start flow are unchanged from the previous screen.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

@export var mode_id: StringName = &"classic"

var _definition: GameModeDefinition
var _registry: MiniGameRegistry
var _duration_ms: int
var _category: StringName
var _practice_level: int
var _picker: OptionButton
var _category_status: Label
var _stats: PremiumStatisticsPanel
var _play: Button
var _body: VBoxContainer
var _starting: bool = false


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	_definition = GameModeRegistry.by_id(mode_id)
	_registry = (load("res://data/game_rules.tres") as GameRules).registry
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(T.GM_PAD_H) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(14))
	page.add_child(column)
	var top := HBoxContainer.new()
	top.name = "PageHeader"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(GameModesKit.back_button(SceneRouter.modes))
	column.add_child(top)
	if _definition == null:
		column.add_child(GameModesKit.text(self, "CATEGORY_UNAVAILABLE", "hero_description"))
		return
	_duration_ms = SaveService.store.round_duration_ms
	if _duration_ms not in _definition.supported_durations:
		_duration_ms = _definition.default_duration_ms
	_category = SaveService.store.preferred_category() if mode_id in [&"category_master", &"zen"] else &""
	_practice_level = SaveService.store.preferred_practice_difficulty() if mode_id == &"zen" else 0
	var accents: Array = T.gm_accents(mode_id)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	_body = VBoxContainer.new()
	_body.name = "DetailBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(T.GM_SECTION_GAP))
	scroll.add_child(_body)

	var intro := VBoxContainer.new()
	intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro.add_theme_constant_override("separation", T.px(6))
	_body.add_child(intro)
	intro.add_child(PremiumModeHero.new(mode_id, 200.0))
	var title: Label = GameModesKit.text(self, String(_definition.name_key), "hero_title", T.GM_TEXT, 1.1)
	title.name = "ModeTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.add_child(title)
	var description: Label = GameModesKit.text(self, String(_definition.description_key), "hero_description",
		T.GM_TEXT_SECONDARY)
	description.name = "ModeDescription"
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.add_child(description)

	var rules := HBoxContainer.new()
	rules.name = "Rules"
	rules.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rules.add_theme_constant_override("separation", T.px(10))
	_body.add_child(rules)
	for rule: Array in rule_cards(_definition):
		rules.add_child(GameModesKit.rule_card(rule[0], rule[1], accents[0], accents[1]))

	if mode_id != &"zen":
		var section := _section("GM_ROUND_DURATION")
		if _definition.supported_durations.size() > 1:
			var duration := PremiumDurationSelector.new()
			duration.selected_ms = _duration_ms
			duration.duration_changed.connect(_choose_duration)
			section.add_child(duration)
		else:
			section.add_child(PremiumDurationSelector.fixed_chip(_duration_ms))

	if mode_id in [&"category_master", &"zen"]:
		var section := _section("SELECT_CATEGORY")
		_picker = _option_button()
		_picker.item_selected.connect(_choose_category)
		section.add_child(_picker)
		_category_status = GameModesKit.text(self, "", "secondary", T.GM_TEXT_MUTED)
		section.add_child(_category_status)
	if mode_id == &"zen":
		var section := _section("PRACTICE_DIFFICULTY")
		var difficulty: OptionButton = _option_button()
		difficulty.add_item("MODE_AUTOMATIC", 0)
		for level: int in range(1, 11):
			difficulty.add_item(str(level), level)
		difficulty.select(clampi(_practice_level, 0, 10))
		difficulty.item_selected.connect(_choose_difficulty)
		section.add_child(difficulty)

	_stats = PremiumStatisticsPanel.new()
	_body.add_child(_stats)
	_play = GameModesKit.primary_button("ACTION_PLAY", 64.0)
	_play.pressed.connect(_start)
	column.add_child(_play)
	_refresh()
	await get_tree().process_frame
	for index: int in range(_body.get_child_count()):
		GameModesKit.enter(_body.get_child(index) as Control, index)


## Three rule tiles per mode [glyph, text], built from the mode definition so numbers stay true.
static func rule_cards(definition: GameModeDefinition) -> Array:
	var last: Array = ["rule_trophy", "GM_RULE_HIGH_SCORE"]
	match definition.id:
		&"survival":
			return [["rule_heart", TranslationServer.translate("GM_RULE_LIVES") % definition.initial_lives],
				["rule_infinity", "GM_RULE_ENDLESS"], last]
		&"marathon":
			return [["rule_stopwatch", TranslationServer.translate("GM_RULE_SECONDS") % (definition.session_duration_ms / 1000)],
				["rule_chart", "GM_RULE_TIMED_RUN"], last]
		&"zen":
			return [["rule_no_deadline", "GM_RULE_NO_DEADLINE"], ["rule_gamepad", "GM_RULE_PRACTICE"],
				["rule_lotus", "GM_RULE_RELAXED"]]
		&"extreme":
			var limit: String = TranslationServer.translate("GM_RULE_ONE_SECOND") if definition.default_duration_ms == 1000 \
				else TranslationServer.translate("GM_RULE_SECONDS") % (definition.default_duration_ms / 1000)
			return [["rule_bolt", limit],
				["rule_level", TranslationServer.translate("GM_RULE_LEVEL_START") % definition.minimum_level], last]
		&"category_master":
			return [["rule_category", "GM_RULE_SELECTED_CATEGORY"], ["rule_one_mistake", "GM_RULE_ONE_MISTAKE"],
				["rule_star", "GM_RULE_MASTERY"]]
	return [["rule_one_mistake", "GM_RULE_ONE_MISTAKE"], ["rule_infinity", "GM_RULE_ENDLESS"], last]


func handle_back() -> void:
	SceneRouter.modes()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_play):
		_refresh()


func _section(key: String) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_theme_constant_override("separation", T.px(10))
	_body.add_child(section)
	section.add_child(GameModesKit.text(self, key, "section", T.GM_TEXT, 0.9))
	return section


func _option_button() -> OptionButton:
	var picker := OptionButton.new()
	picker.custom_minimum_size.y = T.px(54)
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", T.gm_font("secondary_button"))
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		picker.add_theme_color_override("font%s_color" % state, T.GM_TEXT)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var face := StyleBoxFlat.new()
		face.bg_color = T.GM_ELEVATED if state != &"normal" else T.GM_SURFACE
		face.border_color = T.GM_BORDER
		face.set_border_width_all(T.px(1))
		face.set_corner_radius_all(T.px(14))
		face.content_margin_left = T.px(16)
		face.content_margin_right = T.px(16)
		picker.add_theme_stylebox_override(state, face)
	return picker


func _choose_duration(value: int) -> void:
	_duration_ms = value
	_refresh()


func _choose_category(index: int) -> void:
	_category = _picker.get_item_metadata(index)
	_refresh()


func _choose_difficulty(index: int) -> void:
	_practice_level = index
	_refresh()


func _configuration(category: StringName) -> RunConfiguration:
	return ModePresentation.configured_run(mode_id, _duration_ms, category, _practice_level)


func _eligible_count(category: StringName) -> int:
	var option: RunConfigurationSnapshot = _configuration(category).snapshot()
	var matches: Dictionary[StringName, bool] = {}
	var first_level: int = _practice_level if _practice_level > 0 else 1
	var last_level: int = _practice_level if _practice_level > 0 else 10
	for level: int in range(first_level, last_level + 1):
		for game: MiniGameDefinition in ModePolicy.eligible_for(_registry, option, level):
			matches[game.id] = true
	return matches.size()


func _fill_categories() -> void:
	_picker.clear()
	var categories: Array[StringName] = []
	if mode_id == &"zen":
		categories.append(&"")
	categories.append_array(GameModeRegistry.categories(_registry))
	var first_valid: int = -1
	var selected_index: int = -1
	for category: StringName in categories:
		var count: int = _eligible_count(category)
		var key: String = "CATEGORY_ANY" if category.is_empty() else ModePresentation.category_key(category)
		var index: int = _picker.item_count
		_picker.add_item(tr("CATEGORY_AVAILABLE") % [tr(key), count])
		_picker.set_item_metadata(index, category)
		_picker.set_item_disabled(index, count == 0)
		if count > 0:
			if first_valid < 0:
				first_valid = index
			if category == _category:
				selected_index = index
	if selected_index < 0:
		selected_index = first_valid
	_picker.select(selected_index)
	_category = _picker.get_item_metadata(selected_index) if selected_index >= 0 else &""
	var unavailable: bool = _picker.item_count > 0 and first_valid < 0
	for index: int in range(_picker.item_count):
		unavailable = unavailable or _picker.is_item_disabled(index)
	_category_status.text = "CATEGORY_UNAVAILABLE" if unavailable else ""
	_category_status.visible = unavailable


func _refresh() -> void:
	if _picker != null:
		_fill_categories()
	var valid: RunConfiguration = _configuration(_category).validated(_registry) as RunConfiguration
	_play.disabled = _starting or valid == null or (_picker != null and _picker.selected < 0)
	var duration: int = valid.duration_ms if valid != null else _duration_ms
	var practice: bool = valid != null and valid.personalized
	var record: bool = _definition.record_eligible and not practice and mode_id != &"zen"
	var statistics: Dictionary = SaveService.store.mode_statistics(mode_id, duration, _category, practice)
	_stats.show_values(SaveService.store.best_for_mode(mode_id, duration, _category) if record else -1,
		int(statistics.get("runs", 0)), PremiumStatisticsPanel.average(statistics))


func _start() -> void:
	if _starting:
		return
	var valid: RunConfiguration = _configuration(_category).validated(_registry) as RunConfiguration
	if valid == null:
		return
	_starting = true
	_play.disabled = true
	SaveService.store.set_preferred_mode_options(mode_id, _category, _practice_level)
	if mode_id not in [&"zen", &"extreme"]:
		SaveService.store.round_duration_ms = valid.duration_ms
	SaveService.persist()
	SceneRouter.play(valid)

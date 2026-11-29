extends SafeScreen

@export var mode_id: StringName = &"classic"

var _definition: GameModeDefinition
var _registry: MiniGameRegistry
var _duration_ms: int
var _category: StringName
var _practice_level: int
var _picker: OptionButton
var _category_status: Label
var _record: RecordCard
var _play: Button


func _ready() -> void:
	super()
	_definition = GameModeRegistry.by_id(mode_id)
	_registry = (load("res://data/game_rules.tres") as GameRules).registry
	button("CHANGE_MODE", SceneRouter.modes)
	if _definition == null:
		label("CATEGORY_UNAVAILABLE")
		return
	_duration_ms = SaveService.store.round_duration_ms
	if _duration_ms not in _definition.supported_durations:
		_duration_ms = _definition.default_duration_ms
	_category = SaveService.store.preferred_category() if mode_id in [&"category_master", &"zen"] else &""
	_practice_level = SaveService.store.preferred_practice_difficulty() if mode_id == &"zen" else 0
	var glyph := ModeGlyph.new()
	glyph.mode = mode_id
	glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(glyph)
	label(String(_definition.name_key), DesignTokens.HEADING, ModePresentation.color_for(mode_id))
	label(String(_definition.description_key), DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)

	if _definition.supported_durations.size() > 1 and mode_id != &"zen":
		label("SELECT_DURATION", DesignTokens.CAPTION)
		var duration := DurationSelector.new()
		duration.selected_ms = _duration_ms
		duration.duration_changed.connect(_choose_duration)
		content.add_child(duration)
	elif mode_id == &"extreme":
		label(tr("ROUND_DURATION") % tr(RoundDuration.label_key(_duration_ms)), DesignTokens.CAPTION)

	if mode_id in [&"category_master", &"zen"]:
		label("SELECT_CATEGORY", DesignTokens.CAPTION)
		_picker = OptionButton.new()
		_picker.custom_minimum_size.y = DesignTokens.TOUCH
		_picker.fit_to_longest_item = false
		_picker.item_selected.connect(_choose_category)
		content.add_child(_picker)
		_category_status = label("", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if mode_id == &"zen":
		label("PRACTICE_DIFFICULTY", DesignTokens.CAPTION)
		var difficulty := OptionButton.new()
		difficulty.custom_minimum_size.y = DesignTokens.TOUCH
		difficulty.add_item("MODE_AUTOMATIC", 0)
		for level: int in range(1, 11):
			difficulty.add_item(str(level), level)
		difficulty.select(clampi(_practice_level, 0, 10))
		difficulty.item_selected.connect(_choose_difficulty)
		content.add_child(difficulty)

	spacer()
	_record = RecordCard.new()
	content.add_child(_record)
	_play = button("ACTION_PLAY", _start, true)
	_refresh()


func handle_back() -> void:
	SceneRouter.modes()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_play):
		_refresh()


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
	_play.disabled = valid == null or (_picker != null and _picker.selected < 0)
	if valid == null:
		_record.configure(tr("CATEGORY_UNAVAILABLE"))
	elif valid.personalized:
		_record.configure(tr("PRACTICE_NO_RECORD"))
	else:
		_record.configure(tr("BEST_FOR_DURATION") % [tr(RoundDuration.label_key(valid.duration_ms)),
			SaveService.store.best_for_mode(mode_id, valid.duration_ms, _category)])


func _start() -> void:
	var valid: RunConfiguration = _configuration(_category).validated(_registry) as RunConfiguration
	if valid == null:
		return
	SaveService.store.set_preferred_mode_options(mode_id, _category, _practice_level)
	if mode_id not in [&"zen", &"extreme"]:
		SaveService.store.round_duration_ms = valid.duration_ms
	SaveService.persist()
	SceneRouter.play(valid)

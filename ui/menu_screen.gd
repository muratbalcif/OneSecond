class_name MenuScreen
extends SafeScreen

enum Page { MENU, GAME_OVER, SETTINGS }

@export var page: Page
var run_score: int
var failure_reason: StringName
var run_configuration: RunConfiguration
var run_performance: RunPerformance
var previous_best: int = -1
var result_token: int = 0

var _mode: StringName = &"classic"
var _category: StringName = &""
var _category_picker: OptionButton
var _duration_picker: DurationSelector
var _score_label: Label
var _record_card: RecordCard
var _results_label: Label
var _version_label: Label


func _ready() -> void:
	super()
	match page:
		Page.MENU:
			_build_menu()
		Page.GAME_OVER:
			_build_game_over()
		Page.SETTINGS:
			_build_settings()
	_refresh_scores()


func _build_menu() -> void:
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 16)
	content.add_child(navigation)
	_action(navigation, "STATISTICS", &"statistics", SceneRouter.statistics)
	_action(navigation, "ACTION_SETTINGS", &"settings", SceneRouter.settings)
	spacer()

	var brand := TextureRect.new()
	brand.texture = load("res://assets/branding/wordmark.svg") as Texture2D
	brand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand.custom_minimum_size.y = 360.0
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(brand)
	label("MENU_TAGLINE", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	spacer()

	_record_card = RecordCard.new()
	content.add_child(_record_card)
	var duration: Label = label("SELECT_DURATION", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var modes := OptionButton.new()
	modes.custom_minimum_size.y = DesignTokens.TOUCH
	for mode: String in ["classic", "survival", "marathon", "zen", "extreme", "category_master"]:
		modes.add_item("MODE_" + mode.to_upper())
		modes.set_item_metadata(modes.item_count - 1, StringName(mode))
	content.add_child(modes)
	_category_picker = OptionButton.new()
	_category_picker.custom_minimum_size.y = DesignTokens.TOUCH
	var rules := load("res://data/game_rules.tres") as GameRules
	var categories: Array[StringName] = []
	for definition: MiniGameDefinition in rules.registry.definitions:
		if not categories.has(definition.category):
			categories.append(definition.category)
			_category_picker.add_item(String(definition.category))
			_category_picker.set_item_metadata(_category_picker.item_count - 1, definition.category)
	_category_picker.hide()
	content.add_child(_category_picker)
	_category_picker.item_selected.connect(func(index: int) -> void:
		_category = _category_picker.get_item_metadata(index)
		_refresh_scores())
	modes.item_selected.connect(func(index: int) -> void:
		_mode = modes.get_item_metadata(index)
		_category_picker.visible = _mode == &"category_master"
		_category = _category_picker.get_item_metadata(_category_picker.selected) if _category_picker.visible and _category_picker.selected >= 0 else &""
		_duration_picker.visible = _mode not in [&"extreme", &"zen"]
		SaveService.store.set_preferred_mode(_mode)
		SaveService.persist()
		_refresh_scores())
	var selector := DurationSelector.new()
	_duration_picker = selector
	selector.selected_ms = SaveService.store.round_duration_ms
	selector.duration_changed.connect(_on_duration_selected)
	content.add_child(selector)
	for index: int in range(modes.item_count):
		if modes.get_item_metadata(index) == SaveService.store.preferred_mode():
			modes.select(index)
			modes.item_selected.emit(index)
			break
	var key: String = "ACTION_PLAY_PRACTICE" if SettingsService.adaptive_practice else "ACTION_PLAY"
	_action(content, key, &"play", _play_mode, true)


func _build_game_over() -> void:
	spacer()
	var record: bool = is_new_record()
	label("NEW_RECORD" if record else "GAME_OVER_TITLE", DesignTokens.TITLE,
		DesignTokens.REWARD if record else DesignTokens.TEXT_PRIMARY)
	_score_label = label("", DesignTokens.SCORE,
		DesignTokens.REWARD if record else DesignTokens.TEXT_PRIMARY)
	ArcadeTypography.use_tabular(_score_label)
	if not failure_reason.is_empty():
		label(failure_reason, DesignTokens.BODY, DesignTokens.ERROR)
	_record_card = RecordCard.new()
	content.add_child(_record_card)
	_results_label = label("", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	ArcadeTypography.use_tabular(_results_label)
	spacer()
	_action(content, "ACTION_RESTART", &"restart", _restart, true)
	_action(content, "ACTION_MENU", &"home", SceneRouter.menu)
	if FeedbackService.results(result_token, record) and record:
		var celebration := FeedbackPlayer.new()
		add_child(celebration)
		celebration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		celebration.z_index = 4
		celebration.display(&"new_record", Vector2.INF, SettingsService.reduced_motion, 0,
			SaveService.store.effect_intensity)


func _build_settings() -> void:
	_action(content, "ACTION_MENU", &"back", SceneRouter.menu)
	var screen_title: Label = label("ACTION_SETTINGS", DesignTokens.TITLE, DesignTokens.TEXT_PRIMARY)
	screen_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	var sections := VBoxContainer.new()
	sections.add_theme_constant_override("separation", 32)
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sections)

	var gameplay: VBoxContainer = _section(sections, "SETTINGS_GAMEPLAY")
	var selector := DurationSelector.new()
	selector.selected_ms = SaveService.store.round_duration_ms
	selector.duration_changed.connect(_on_duration_selected)
	gameplay.add_child(selector)
	_toggle(gameplay, "SETTINGS_ONE_HANDED", &"accessibility",
		SettingsService.one_handed, SettingsService.set_one_handed)
	_toggle(gameplay, "SETTINGS_ADAPTIVE_PRACTICE", &"timer",
		SettingsService.adaptive_practice, _set_practice)

	var audio: VBoxContainer = _section(sections, "SETTINGS_AUDIO")
	_toggle(audio, "SOUND_EFFECTS", &"sound", SaveService.store.sound, SettingsService.set_sound)
	_toggle(audio, "MUSIC", &"music", SaveService.store.music_enabled, SettingsService.set_music_enabled)
	_toggle(audio, "TIME_WARNINGS", &"timer", SaveService.store.time_warnings, SettingsService.set_time_warnings)
	_audio_volume(audio, "MASTER_VOLUME", SaveService.store.master_volume, SettingsService.set_master_volume)
	_audio_volume(audio, "SFX_VOLUME", SaveService.store.sfx_volume, SettingsService.set_sfx_volume)
	_audio_volume(audio, "UI_VOLUME", SaveService.store.ui_volume, SettingsService.set_ui_volume)
	_audio_volume(audio, "MUSIC_VOLUME", SaveService.store.music_volume, SettingsService.set_music_volume)
	var haptics: VBoxContainer = _section(sections, "SETTINGS_HAPTICS_SECTION")
	_toggle(haptics, "SETTINGS_HAPTICS", &"vibration", SaveService.store.haptics, SettingsService.set_haptics)

	var language: VBoxContainer = _section(sections, "SETTINGS_LANGUAGE")
	var languages := OptionButton.new()
	languages.custom_minimum_size.y = DesignTokens.TOUCH
	languages.fit_to_longest_item = false
	languages.add_item("LANGUAGE_EN")
	languages.add_item("LANGUAGE_TR")
	languages.select(1 if SaveService.store.language == "tr" else 0)
	languages.item_selected.connect(_set_language)
	language.add_child(languages)

	var accessibility: VBoxContainer = _section(sections, "SETTINGS_ACCESSIBILITY")
	_toggle(accessibility, "HIGH_CONTRAST", &"accessibility",
		SettingsService.high_contrast, SettingsService.set_high_contrast)
	_toggle(accessibility, "REDUCED_MOTION", &"timer",
		SettingsService.reduced_motion, SettingsService.set_reduced_motion)
	_detail(accessibility, "EFFECT_INTENSITY")
	var intensity := OptionButton.new()
	intensity.custom_minimum_size.y = DesignTokens.TOUCH
	intensity.fit_to_longest_item = false
	intensity.add_item("EFFECT_MINIMAL", SaveStore.EffectIntensity.MINIMAL)
	intensity.add_item("EFFECT_STANDARD", SaveStore.EffectIntensity.STANDARD)
	intensity.add_item("EFFECT_ENHANCED", SaveStore.EffectIntensity.ENHANCED)
	intensity.select(SaveService.store.effect_intensity)
	intensity.item_selected.connect(func(index: int) -> void:
		SettingsService.set_effect_intensity(intensity.get_item_id(index)))
	accessibility.add_child(intensity)

	var about: VBoxContainer = _section(sections, "SETTINGS_ABOUT")
	_action(about, "TUTORIAL", &"play", SceneRouter.tutorial)
	_version_label = _detail(about, "")
	_detail(about, "ABOUT_PRIVACY")
	_detail(about, "ABOUT_LICENSES")


func _action(parent: Container, key: String, icon: StringName, run: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = key
	item.icon = ArcadeIcons.texture(icon)
	item.add_theme_constant_override("icon_max_width", DesignTokens.ICON)
	item.add_theme_font_size_override("font_size", DesignTokens.HEADING if primary else DesignTokens.BODY)
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if primary:
		item.theme_type_variation = &"PrimaryButton"
	item.pressed.connect(run)
	parent.add_child(item)
	return item


func _section(parent: VBoxContainer, key: String) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 12)
	parent.add_child(section)
	var title := _detail(section, key)
	title.add_theme_color_override("font_color", DesignTokens.ACCENT)
	return section


func _detail(parent: VBoxContainer, message: String) -> Label:
	var item := Label.new()
	item.text = message
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", DesignTokens.BODY)
	item.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	parent.add_child(item)
	return item


func _toggle(parent: VBoxContainer, key: String, icon: StringName, enabled: bool, update: Callable) -> void:
	var item := CheckButton.new()
	item.text = key
	item.icon = ArcadeIcons.texture(icon)
	item.add_theme_constant_override("icon_max_width", DesignTokens.ICON)
	item.add_theme_font_size_override("font_size", DesignTokens.BODY)
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.set_pressed_no_signal(enabled)
	item.toggled.connect(update)
	parent.add_child(item)


func _audio_volume(parent: VBoxContainer, key: String, gain: float, update: Callable) -> void:
	var row := VolumeSettingRow.new()
	row.configure(key, gain)
	row.adjusted.connect(update)
	parent.add_child(row)


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_scores()


func is_new_record() -> bool:
	return run_configuration != null and not run_configuration.personalized 		and previous_best >= 0 and run_score > previous_best


func _refresh_scores() -> void:
	if _version_label != null:
		var version: String = str(ProjectSettings.get_setting("application/config/version", ""))
		_version_label.text = tr("APP_VERSION") % (version if not version.is_empty() else "1.0")
	if _score_label != null:
		_score_label.text = str(run_score)
	var duration_ms: int = run_configuration.duration_ms if run_configuration != null else SaveService.store.round_duration_ms
	var mode: StringName = run_configuration.mode_id if run_configuration != null else _mode
	var category: StringName = run_configuration.selected_category if run_configuration != null else _category
	if mode == &"extreme":
		duration_ms = 1000
	var duration_label: String = tr(RoundDuration.label_key(duration_ms))
	if _record_card != null:
		var practice: bool = run_configuration.personalized if run_configuration != null else SettingsService.adaptive_practice
		if practice or mode == &"zen":
			_record_card.configure(tr("PRACTICE_NO_RECORD"))
		else:
			var previous: String = tr("PREVIOUS_RECORD") % previous_best if is_new_record() and previous_best > 0 else ""
			_record_card.configure(tr("BEST_FOR_DURATION") % [
				duration_label, SaveService.store.best_for_mode(mode, duration_ms, category),
			], previous)
	if _results_label != null:
		var lines: PackedStringArray = [tr("MODE_" + String(mode).to_upper())]
		if mode != &"zen":
			lines.append(tr("ROUND_DURATION") % duration_label)
		if run_performance != null:
			lines.append(tr("HIGHEST_LEVEL") % run_performance.highest_difficulty)
			lines.append(tr("LONGEST_STREAK") % run_performance.longest_streak)
			if run_performance.average_reaction_ms >= 0:
				lines.append(tr("REACTION_TIME") % run_performance.average_reaction_ms)
		_results_label.text = "\n".join(lines)


func _on_duration_selected(duration_ms: int) -> void:
	SettingsService.set_round_duration(duration_ms)
	_refresh_scores()


func _restart() -> void:
	SceneRouter.play(run_configuration)


func _set_language(index: int) -> void:
	SettingsService.set_language("tr" if index == 1 else "en")


func _set_practice(enabled: bool) -> void:
	SettingsService.adaptive_practice = enabled


func _play_mode() -> void:
	SceneRouter.play(RunConfiguration.new(SaveService.store.round_duration_ms, not SettingsService.one_handed, SettingsService.adaptive_practice and _mode == &"classic", false, _mode, _category))

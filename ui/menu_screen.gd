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
	_cosmetic_shortcuts()
	spacer()

	var brand := TextureRect.new()
	brand.texture = load("res://assets/branding/wordmark.svg") as Texture2D
	brand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand.custom_minimum_size.y = 270.0
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(brand)
	label("MENU_TAGLINE", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	spacer()

	_record_card = RecordCard.new()
	content.add_child(_record_card)
	var configuration: RunConfiguration = SceneRouter.preferred_configuration()
	_mode = configuration.mode_id
	var definition: GameModeDefinition = GameModeRegistry.by_id(_mode)
	if definition != null:
		label(String(definition.name_key), DesignTokens.BODY, ModePresentation.color_for(_mode))
	if _mode not in [&"zen", &"extreme"]:
		var duration: Label = label("SELECT_DURATION", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var selector := DurationSelector.new()
		selector.selected_ms = configuration.duration_ms
		selector.duration_changed.connect(_on_duration_selected)
		content.add_child(selector)
	elif _mode == &"extreme":
		label(tr("ROUND_DURATION") % tr(RoundDuration.label_key(1000)), DesignTokens.CAPTION)
	else:
		label("UNLIMITED_TIME", DesignTokens.CAPTION)
	var key: String = "ACTION_PLAY_PRACTICE" if configuration.personalized and _mode == &"classic" else "ACTION_PLAY"
	var quick := _action(content, key, &"play", _play_mode, true)
	quick.tooltip_text = tr("QUICK_PLAY")
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 16)
	content.add_child(more)
	_action(more, "GAME_MODES", &"settings", SceneRouter.modes)
	_action(more, "PROG_DAILY", &"timer", SceneRouter.progression.bind(&"daily"))
	_build_progress_header()
	_build_online_menu()


func _cosmetic_shortcuts() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.offset_left = -560.0
	row.offset_right = -56.0
	row.offset_top = 260.0
	row.offset_bottom = 404.0
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var wallet := Label.new()
	wallet.text = tr("OS11_WALLET_BALANCE") % CosmeticService.wallet_balance()
	wallet.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	wallet.add_theme_color_override("font_color", DesignTokens.REWARD)
	wallet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(wallet)
	var shop := Button.new()
	shop.text = tr("COS_SHOP_TITLE")
	shop.custom_minimum_size = Vector2(190, DesignTokens.TOUCH)
	shop.pressed.connect(SceneRouter.shop)
	row.add_child(shop)
	var customization := Button.new()
	customization.text = tr("COS_CUSTOMIZATION_TITLE")
	customization.custom_minimum_size = Vector2(190, DesignTokens.TOUCH)
	customization.pressed.connect(SceneRouter.customization)
	row.add_child(customization)


func _build_online_menu() -> void:
	if not OnlineService.configured():
		return
	var row := HBoxContainer.new()
	content.add_child(row)
	var status: Label = label(OnlineService.status_key(), DesignTokens.CAPTION)
	_online_menu_update(row, status)
	OnlineService.changed.connect(_online_menu_update.bind(row, status))
	var boards: Button = _action(row, "OS10_LEADERBOARDS", &"statistics", SceneRouter.online.bind(&"leaderboards"))
	var friends: Button = _action(row, "OS10_FRIENDS", &"home", SceneRouter.online.bind(&"friends"))
	_action(row, "OS10_ACCOUNT", &"settings", SceneRouter.online.bind(&"account"))
	_online_buttons_update(boards, friends)
	OnlineService.changed.connect(_online_buttons_update.bind(boards, friends))


func _online_menu_update(row: HBoxContainer, status: Label) -> void:
	status.text = OnlineService.status_key()
	row.visible = OnlineService.enabled("FEATURE_ONLINE_AUTH")


func _online_buttons_update(boards: Button, friends: Button) -> void:
	boards.visible = OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS")
	friends.visible = OnlineService.enabled("FEATURE_FRIENDS")


func _build_progress_header() -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var level: Dictionary = domain.level_progress()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	content.add_child(row)
	ProgressionWidgets.avatar(row, domain.data["profile"]["avatar_id"])
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	ProgressionWidgets.action(column, tr("PROG_MENU_LEVEL") % level["level"], SceneRouter.progression)
	ProgressionWidgets.meter(column, int(level["earned"]), int(level["required"]))
	var streak: int = int(domain.data["profile"]["current_daily_streak"])
	if streak > 0:
		ProgressionWidgets.text(column, tr("PROG_CURRENT_STREAK") % streak, DesignTokens.CAPTION)


func _build_daily_result() -> void:
	label("PROG_DAILY", DesignTokens.TITLE)
	_score_label = label("", DesignTokens.SCORE, DesignTokens.REWARD)
	ArcadeTypography.use_tabular(_score_label)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(details)
	_results_label = ProgressionWidgets.text(details, "", DesignTokens.HEADING)
	_action(content, "ACTION_RESTART", &"restart", _restart, true)
	_action(content, "ACTION_MENU", &"home", SceneRouter.menu)
	FeedbackService.results(result_token, is_new_record(), failure_reason)


func _refresh_daily_result() -> void:
	var challenge: DailyChallenge = run_configuration.daily_challenge
	_score_label.text = tr("PROG_DAILY_ROUND") % [run_score, DailyChallenge.ROUND_COUNT]
	var record: int = int(ProgressionService.progression.data["daily_challenges"].get(challenge.id, -1))
	var lines: PackedStringArray = [
		tr("PROG_CHALLENGE_DATE") % challenge.date,
		tr("ROUND_DURATION") % tr(RoundDuration.label_key(challenge.duration_ms)),
		tr("SESSION_FAILED_ROUNDS") % run_performance.failed_rounds,
		tr("PROG_DAILY_BEST") % record if record >= 0 else tr("PROG_NO_DAILY_RECORD"),
		tr("PROG_DAILY_XP_RESULT") % run_performance.progression_xp,
	]
	if failure_reason != &"DAILY_CHALLENGE_COMPLETE" and not failure_reason.is_empty():
		lines.append(tr(failure_reason))
	if run_performance.progression_first_daily:
		lines.append(tr("PROG_DAILY_AWARDED"))
	elif ProgressionService.progression.data["reward_ledger"].has("daily:%s:completion" % challenge.date):
		lines.append(tr("PROG_DAILY_ALREADY_AWARDED"))
	else:
		lines.append(tr("PROG_DAILY_NO_REWARD"))
	_append_progression_details(lines, true)
	_results_label.text = "\n".join(lines)


func _append_progression_details(lines: PackedStringArray, list_achievements: bool = false) -> void:
	if not list_achievements and run_performance.progression_xp > 0:
		lines.append(tr("PROG_DAILY_XP_RESULT") % run_performance.progression_xp)
	if run_performance.progression_missions > 0:
		lines.append(tr("PROG_EVENT_MISSION_COMPLETE") % run_performance.progression_missions)
	if not run_performance.progression_achievements.is_empty():
		lines.append(tr("PROG_EVENT_ACHIEVEMENT_UNLOCKED") % run_performance.progression_achievements.size())
		if list_achievements:
			for id: String in run_performance.progression_achievements:
				lines.append(tr(id + "_TITLE"))


func _build_game_over() -> void:
	if run_configuration != null and run_configuration.daily_challenge != null and run_performance != null:
		_build_daily_result()
		return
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
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 16)
	content.add_child(navigation)
	_action(navigation, "CHANGE_MODE", &"settings", SceneRouter.modes)
	_action(navigation, "ACTION_MENU", &"home", SceneRouter.menu)
	if FeedbackService.results(result_token, record, failure_reason) and record:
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
	var privacy: VBoxContainer = _section(sections, "MONETIZATION_PRIVACY")
	var privacy_options: Button = _action(privacy, "MONETIZATION_PRIVACY_OPTIONS", &"settings", MonetizationService.show_privacy_options)
	privacy_options.disabled = not MonetizationService.privacy_options_available()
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
	if run_configuration != null and run_configuration.daily_challenge != null:
		return previous_best >= 0 and run_score > previous_best and failure_reason == &"DAILY_CHALLENGE_COMPLETE"
	return run_configuration != null and run_configuration.snapshot().record_eligible \
		and previous_best >= 0 and run_score > previous_best


func _refresh_scores() -> void:
	if _version_label != null:
		var version: String = str(ProjectSettings.get_setting("application/config/version", ""))
		_version_label.text = tr("APP_VERSION") % (version if not version.is_empty() else "1.0")
	if _score_label != null:
		if run_configuration != null and run_configuration.daily_challenge != null and run_performance != null:
			_refresh_daily_result()
			return
		_score_label.text = str(run_score)
	if page == Page.SETTINGS:
		return
	var configuration: RunConfiguration = run_configuration
	if configuration == null:
		configuration = SceneRouter.preferred_configuration()
	var duration_ms: int = configuration.duration_ms
	var mode: StringName = configuration.mode_id
	var category: StringName = configuration.selected_category
	if mode == &"extreme":
		duration_ms = 1000
	var duration_label: String = tr(RoundDuration.label_key(duration_ms))
	if _record_card != null:
		if not configuration.snapshot().record_eligible:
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
		if not category.is_empty():
			lines.append(tr(ModePresentation.category_key(category)))
		if run_performance != null:
			_append_mode_details(lines, mode)
			lines.append(tr("HIGHEST_LEVEL") % run_performance.highest_difficulty)
			lines.append(tr("LONGEST_STREAK") % run_performance.longest_streak)
			if run_performance.average_reaction_ms >= 0:
				lines.append(tr("REACTION_TIME") % run_performance.average_reaction_ms)
			_append_progression_details(lines)
		_results_label.text = "\n".join(lines)


@warning_ignore("integer_division")
func _append_mode_details(lines: PackedStringArray, mode: StringName) -> void:
	match mode:
		&"survival":
			lines.append(tr("LIVES_CONSUMED") % run_performance.lives_consumed)
			lines.append(tr("TOTAL_SUCCESSFUL_ROUNDS") % run_performance.successful_rounds)
		&"marathon":
			var elapsed_seconds: int = run_performance.session_active_ms / 1000
			lines.append(tr("SESSION_PLAYED_TIME") % [elapsed_seconds / 60, elapsed_seconds % 60])
			lines.append(tr("SESSION_COMPLETED_ROUNDS") % run_performance.round_count)
			lines.append(tr("SESSION_FAILED_ROUNDS") % run_performance.failed_rounds)
		&"zen":
			lines.append(tr("TOTAL_SUCCESSFUL_ROUNDS") % run_performance.successful_rounds)
			var categories := PackedStringArray()
			for practiced: StringName in run_performance.practiced_categories:
				categories.append(tr(ModePresentation.category_key(practiced)))
			if not categories.is_empty():
				lines.append(tr("PRACTICED_CATEGORIES") % ", ".join(categories))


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
	SceneRouter.play()

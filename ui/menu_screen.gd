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
var _mode_chips: HBoxContainer
var _stat_grid: GridContainer
var _reward_row: HBoxContainer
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
	content.add_theme_constant_override("separation", 24)
	_build_progress_header()
	var brand := TextureRect.new()
	brand.texture = load("res://assets/home/logo.svg") as Texture2D
	brand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand.custom_minimum_size.y = 420.0
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(brand)
	label("MENU_TAGLINE", DesignTokens.HEADING, DesignTokens.TEXT_SECONDARY)
	spacer()
	var configuration: RunConfiguration = SceneRouter.preferred_configuration()
	_mode = configuration.mode_id
	var key: String = "ACTION_PLAY_PRACTICE" if configuration.personalized and _mode == &"classic" else "ACTION_PLAY"
	var play := _action(content, key, &"play", _play_mode, true)
	play.tooltip_text = tr("QUICK_PLAY")
	_style_play(play, &"play", 250, 92)
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 24)
	content.add_child(tiles)
	_home_tile(tiles, "HOME_GAME_MODES", "tile_modes", Color("#3FE59A"), SceneRouter.modes)
	_home_tile(tiles, "HOME_DAILY", "tile_daily", Color("#A98BFF"), SceneRouter.progression.bind(&"daily"))
	_home_tile(tiles, "PROG_MISSIONS", "tile_missions", Color("#FF6B86"), SceneRouter.progression.bind(&"missions"))
	_build_online_menu()
	spacer()


func _style_play(play: Button, glyph_name: StringName, height: int, font_size: int) -> void:
	play.custom_minimum_size.y = height
	play.icon = null
	# The button keeps its text for accessibility; a centered icon+label row draws it like the mockup.
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		play.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	var face := HBoxContainer.new()
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_theme_constant_override("separation", 28)
	play.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ink := Color("#0B1F1A")
	var glyph := TextureRect.new()
	glyph.texture = ArcadeIcons.texture(glyph_name)
	glyph.custom_minimum_size = Vector2(font_size, font_size) * 0.87
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.modulate = ink
	face.add_child(glyph)
	var caption := Label.new()
	caption.text = play.text
	caption.add_theme_font_override("font", _bold_font(play))
	caption.add_theme_font_size_override("font_size", font_size)
	caption.add_theme_color_override("font_color", ink)
	face.add_child(caption)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#7CF7C4") if state in [&"hover", &"focus"] else Color("#5BEBB0")
		if state in [&"pressed", &"hover_pressed"]:
			fill.bg_color = Color("#43C994")
		fill.border_color = Color("#B6FFE2")
		fill.border_width_top = 4
		fill.set_corner_radius_all(height / 2)
		fill.shadow_color = Color(0.36, 0.92, 0.69, 0.35)
		fill.shadow_size = 36
		play.add_theme_stylebox_override(state, fill)


func _home_tile(parent: Container, key: String, art: String, tone: Color, run: Callable) -> void:
	var tile := ArcadeButton.new()
	tile.text = key
	tile.icon = load("res://assets/home/%s.svg" % art) as Texture2D
	tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tile.custom_minimum_size.y = 300
	tile.size_flags_stretch_ratio = 1.0
	tile.add_theme_constant_override("icon_max_width", 112)
	tile.add_theme_constant_override("h_separation", 18)
	tile.add_theme_font_override("font", _bold_font(tile))
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var panel := StyleBoxFlat.new()
		panel.bg_color = tone.darkened(0.78 if state == &"normal" else 0.68)
		panel.border_color = Color(tone, 0.85 if state == &"normal" else 1.0)
		panel.set_border_width_all(3)
		panel.set_corner_radius_all(32)
		panel.set_content_margin_all(20)
		panel.content_margin_top = 34
		panel.shadow_color = Color(tone, 0.18)
		panel.shadow_size = 16
		tile.add_theme_stylebox_override(state, panel)
	tile.pressed.connect(run)
	parent.add_child(tile)
	tile.add_theme_font_size_override("font_size", 34)


func _bold_font(host: Control) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = host.get_theme_default_font()
	bold.variation_embolden = 0.9
	return bold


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
	row.add_theme_constant_override("separation", 24)
	content.add_child(row)
	var portrait := TextureRect.new()
	var avatar_path: String = "res://assets/cosmetics/icons/%s.svg" % CosmeticService.loadout.avatar_id
	portrait.texture = load(avatar_path if ResourceLoader.exists(avatar_path)
		else "res://assets/cosmetics/icons/avatar_default.svg") as Texture2D
	portrait.custom_minimum_size = Vector2(150, 150)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(portrait)
	var ring := TextureRect.new()
	ring.texture = load("res://assets/home/avatar_ring.svg") as Texture2D
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.add_child(ring)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 8)
	row.add_child(column)
	var level_label := Label.new()
	level_label.text = tr("HOME_LEVEL") % level["level"]
	level_label.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	level_label.add_theme_font_override("font", _bold_font(row))
	column.add_child(level_label)
	var player_name: String = domain.data["profile"]["display_name"]
	if not player_name.is_empty():
		var name_label := Label.new()
		name_label.text = player_name
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
		name_label.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
		var pill := StyleBoxFlat.new()
		pill.bg_color = Color("#0C0F1E")
		pill.set_corner_radius_all(16)
		pill.content_margin_left = 16
		pill.content_margin_right = 16
		name_label.add_theme_stylebox_override("normal", pill)
		name_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(name_label)
	var meter: ProgressBar = ProgressionWidgets.meter(column, int(level["earned"]), int(level["required"]))
	meter.custom_minimum_size = Vector2(240, 16)
	meter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(WalletChip.new())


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
	var record: bool = is_new_record()
	var tone: Color = DesignTokens.REWARD if record else DesignTokens.TEXT_PRIMARY
	var hero := PanelContainer.new()
	var hero_style := StyleBoxFlat.new()
	hero_style.bg_color = Color("#1A1F3A")
	hero_style.border_color = DesignTokens.REWARD if record else Color("#2C3452")
	hero_style.set_border_width_all(3)
	hero_style.set_corner_radius_all(44)
	hero_style.set_content_margin_all(32)
	hero_style.shadow_color = Color(DesignTokens.REWARD, 0.25) if record else Color(0, 0, 0, 0.3)
	hero_style.shadow_size = 28
	hero.add_theme_stylebox_override("panel", hero_style)
	content.add_child(hero)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 8)
	hero.add_child(stack)
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", 16)
	stack.add_child(heading)
	if record:
		heading.add_child(ProgressionWidgets.art("res://assets/missions/trophy.svg", 72))
	var title := Label.new()
	title.text = "NEW_RECORD" if record else "GAME_OVER_TITLE"
	title.add_theme_font_override("font", _bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.TITLE)
	title.add_theme_color_override("font_color", tone)
	heading.add_child(title)
	_score_label = Label.new()
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_override("font", _bold_font(_score_label))
	_score_label.add_theme_font_size_override("font_size", 190)
	_score_label.add_theme_color_override("font_color", tone)
	ArcadeTypography.use_tabular(_score_label)
	stack.add_child(_score_label)
	if not failure_reason.is_empty():
		var reason: Label = ProgressionWidgets.pill(stack, tr(failure_reason), DesignTokens.ERROR)
		reason.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_mode_chips = HBoxContainer.new()
	_mode_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	_mode_chips.add_theme_constant_override("separation", 12)
	stack.add_child(_mode_chips)
	_record_card = RecordCard.new()
	content.add_child(_record_card)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 16)
	scroll.add_child(details)
	_stat_grid = GridContainer.new()
	_stat_grid.columns = 2
	_stat_grid.add_theme_constant_override("h_separation", 16)
	_stat_grid.add_theme_constant_override("v_separation", 16)
	details.add_child(_stat_grid)
	_reward_row = HBoxContainer.new()
	_reward_row.add_theme_constant_override("separation", 16)
	details.add_child(_reward_row)
	var again := ArcadeButton.new()
	again.text = "ACTION_RESTART"
	again.primary = true
	again.pressed.connect(_restart)
	content.add_child(again)
	_style_play(again, &"restart", 170, 60)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 16)
	content.add_child(navigation)
	_action(navigation, "CHANGE_MODE", &"settings", SceneRouter.modes)
	_action(navigation, "ACTION_MENU", &"home", SceneRouter.menu)
	var first_presentation: bool = FeedbackService.results(result_token, record, failure_reason)
	if first_presentation and run_configuration != null:
		# Let the score land before an eligible interstitial covers it.
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			if is_inside_tree():
				MonetizationService.show_game_over_interstitial(String(run_configuration.mode_id), not failure_reason.is_empty()))
	if first_presentation and record:
		var celebration := FeedbackPlayer.new()
		add_child(celebration)
		celebration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		celebration.z_index = 4
		celebration.display(&"new_record", Vector2.INF, SettingsService.reduced_motion, 0,
			SaveService.store.effect_intensity)


func _build_settings() -> void:
	header("ACTION_SETTINGS", SceneRouter.menu)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	var sections := VBoxContainer.new()
	sections.add_theme_constant_override("separation", 16)
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(sections)

	var gameplay: VBoxContainer = _section(sections, "SETTINGS_GAMEPLAY")
	_detail(gameplay, "SELECT_DURATION").add_theme_font_size_override("font_size", DesignTokens.CAPTION + 4)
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
	var item := ArcadeButton.new()
	item.text = key
	item.icon = ArcadeIcons.texture(icon)
	item.add_theme_constant_override("icon_max_width", DesignTokens.ICON)
	item.add_theme_font_size_override("font_size", DesignTokens.HEADING if primary else DesignTokens.BODY)
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.primary = primary
	item.pressed.connect(run)
	parent.add_child(item)
	return item


func _section(parent: VBoxContainer, key: String) -> VBoxContainer:
	var title := Label.new()
	title.text = key
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	title.add_theme_font_override("font", _bold_font(parent))
	title.add_theme_color_override("font_color", DesignTokens.ACCENT)
	parent.add_child(title)
	var card := PanelContainer.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#161B2E")
	panel.border_color = Color("#2C3452")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(26)
	panel.content_margin_left = 24
	panel.content_margin_right = 24
	panel.content_margin_top = 16
	panel.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", panel)
	parent.add_child(card)
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 8)
	card.add_child(section)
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
	var item := ArcadeSwitch.new()
	item.text = key
	item.icon = ArcadeIcons.texture(icon)
	item.add_theme_font_size_override("font_size", DesignTokens.BODY)
	item.custom_minimum_size.y = DesignTokens.TOUCH
	item.set_pressed_no_signal(enabled)
	item.custom_minimum_size.y = 112
	item.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.04)
	hover.set_corner_radius_all(16)
	item.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	for state: StringName in [&"hover", &"hover_pressed"]:
		item.add_theme_stylebox_override(state, hover)
	item.add_theme_color_override("font_pressed_color", DesignTokens.TEXT_PRIMARY)
	item.add_theme_color_override("font_hover_pressed_color", DesignTokens.TEXT_PRIMARY)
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
	if _stat_grid != null:
		_refresh_result_details(mode, duration_label, category)


func _refresh_result_details(mode: StringName, duration_label: String, category: StringName) -> void:
	for holder: Container in [_mode_chips, _stat_grid, _reward_row]:
		for child: Node in holder.get_children():
			child.queue_free()
	ProgressionWidgets.pill(_mode_chips, tr("MODE_" + String(mode).to_upper()), DesignTokens.ACCENT)
	if mode != &"zen":
		ProgressionWidgets.pill(_mode_chips, duration_label, DesignTokens.ACCENT)
	if not category.is_empty():
		ProgressionWidgets.pill(_mode_chips, tr(ModePresentation.category_key(category)), DesignTokens.ACCENT)
	if run_performance == null:
		return
	var stats: Array[Array] = _mode_stats(mode)
	stats.append(["HIGHEST_LEVEL", run_performance.highest_difficulty, &"bolt"])
	stats.append(["LONGEST_STREAK", run_performance.longest_streak, &"target"])
	if run_performance.average_reaction_ms >= 0:
		stats.append(["REACTION_TIME", run_performance.average_reaction_ms, &"clock"])
	for stat: Array in stats:
		ProgressionWidgets.stat_tile(_stat_grid, tr(stat[0]), stat[1], stat[2], DesignTokens.TEXT_PRIMARY, _bold_font(_stat_grid))
	var rewards: Array[Array] = []
	if run_performance.progression_xp > 0:
		rewards.append(["PROG_DAILY_XP_RESULT", run_performance.progression_xp, &"xp"])
	if run_performance.progression_missions > 0:
		rewards.append(["PROG_EVENT_MISSION_COMPLETE", run_performance.progression_missions, &"check"])
	if not run_performance.progression_achievements.is_empty():
		rewards.append(["PROG_EVENT_ACHIEVEMENT_UNLOCKED", run_performance.progression_achievements.size(), &"trophy"])
	for reward: Array in rewards:
		ProgressionWidgets.stat_tile(_reward_row, tr(reward[0]), reward[1], reward[2], DesignTokens.REWARD, _bold_font(_reward_row))


## Mode-specific result stats as [format key, value, icon].
@warning_ignore("integer_division")
func _mode_stats(mode: StringName) -> Array[Array]:
	var stats: Array[Array] = []
	match mode:
		&"survival":
			stats.append(["LIVES_CONSUMED", run_performance.lives_consumed, &"target"])
			stats.append(["TOTAL_SUCCESSFUL_ROUNDS", run_performance.successful_rounds, &"check"])
		&"marathon":
			var elapsed_seconds: int = run_performance.session_active_ms / 1000
			stats.append(["SESSION_PLAYED_TIME", [elapsed_seconds / 60, elapsed_seconds % 60], &"clock"])
			stats.append(["SESSION_COMPLETED_ROUNDS", run_performance.round_count, &"check"])
			stats.append(["SESSION_FAILED_ROUNDS", run_performance.failed_rounds, &"target"])
		&"zen":
			stats.append(["TOTAL_SUCCESSFUL_ROUNDS", run_performance.successful_rounds, &"check"])
			var categories := PackedStringArray()
			for practiced: StringName in run_performance.practiced_categories:
				categories.append(tr(ModePresentation.category_key(practiced)))
			if not categories.is_empty():
				stats.append(["PRACTICED_CATEGORIES", ", ".join(categories), &"play"])
	return stats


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

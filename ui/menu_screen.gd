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
var _result_session: ResultSession
var _reward_busy: bool = false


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
	brand.custom_minimum_size.y = 360.0
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(brand)
	label("MENU_TAGLINE", DesignTokens.HEADING, DesignTokens.TEXT_SECONDARY)
	spacer()
	var configuration: RunConfiguration = SceneRouter.preferred_configuration()
	_mode = configuration.mode_id
	var key: String = "ACTION_PLAY_PRACTICE" if configuration.personalized and _mode == &"classic" else "ACTION_PLAY"
	var play := _action(content, key, &"play", _play_mode, true)
	play.tooltip_text = tr("QUICK_PLAY")
	_style_play(play, &"play", 220, 84)
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 20)
	content.add_child(tiles)
	HubWidgets.row_tile(tiles, "HOME_GAME_MODES", load("res://assets/home/tile_modes.svg") as Texture2D,
		Color("#3FE59A"), SceneRouter.modes)
	HubWidgets.row_tile(tiles, "PROG_MISSIONS", load("res://assets/home/tile_missions.svg") as Texture2D,
		Color("#FF6B86"), SceneRouter.progression.bind(&"missions"))
	HubWidgets.banner(content, "HOME_DAILY", "HOME_DAILY_DESC",
		load("res://assets/missions/calendar.svg") as Texture2D, Color("#A98BFF"),
		SceneRouter.progression.bind(&"daily"), load("res://assets/missions/trophy.svg") as Texture2D)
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


func _bold_font(host: Control) -> FontVariation:
	return HubWidgets.bold_font(host)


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
	meter.custom_minimum_size = Vector2(280, 18)
	meter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var xp := Label.new()
	xp.text = tr("HOME_XP") % [int(level["earned"]), int(level["required"])]
	xp.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 4)
	xp.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	column.add_child(xp)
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
	content.add_theme_constant_override("separation", 12)
	_result_session = ResultSessionService.active
	if _result_session == null:
		_result_session = ResultSession.new()
		_result_session.raw_score = run_score
		_result_session.rewarded_score = run_score
		_result_session.failure_reason = failure_reason
		_result_session.configuration = run_configuration
		_result_session.previous_best = previous_best
		_result_session.result_token = result_token
		if run_configuration != null:
			_result_session.mode_id = run_configuration.mode_id
			_result_session.duration_ms = run_configuration.duration_ms
	var record: bool = is_new_record()
	var display_score: int = _result_session.display_score() if _result_session != null else run_score
	var mode_key: String = tr("MODE_" + String(_result_session.mode_id).to_upper())
	var duration_key: String = tr(RoundDuration.label_key(_result_session.duration_ms))
	var best_text: String = ""
	if _result_session.previous_best >= 0:
		best_text = tr("OS27_BEST_LINE") % [duration_key, maxi(_result_session.previous_best, _result_session.raw_score)]
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 14)
	scroll.add_child(details)
	_score_label = GameResultLayout.hero(details, record, display_score, failure_reason, mode_key, duration_key, best_text)
	_mode_chips = HBoxContainer.new()
	_stat_grid = GridContainer.new()
	_reward_row = HBoxContainer.new()
	var stats: Array[Dictionary] = []
	if run_performance != null:
		stats.append({"icon": &"statistics", "value": run_performance.highest_difficulty, "label": "OS27_HIGHEST_LEVEL", "tone": DesignTokens.REWARD})
		stats.append({"icon": &"challenges", "value": run_performance.longest_streak, "label": "OS27_LONGEST_STREAK", "tone": DesignTokens.REWARD})
		var reaction: String = "—" if run_performance.average_reaction_ms < 0 else tr("OS27_REACTION_MS") % run_performance.average_reaction_ms
		stats.append({"icon": &"timer", "value": reaction, "label": "OS27_AVG_REACTION", "tone": DesignTokens.PRIMARY})
		GameResultLayout.stats_row(details, stats)
		var rewards: Array[Dictionary] = []
		if run_performance.progression_xp > 0:
			rewards.append({"icon": &"play", "value": "+%d XP" % run_performance.progression_xp, "label": "OS27_XP_EARNED", "tone": DesignTokens.PRIMARY, "ratio": 1.4})
		if run_performance.progression_missions > 0:
			rewards.append({"icon": &"check", "value": str(run_performance.progression_missions), "label": "OS27_MISSIONS_DONE", "tone": DesignTokens.PRIMARY})
		if not run_performance.progression_achievements.is_empty():
			rewards.append({"icon": &"trophy", "value": str(run_performance.progression_achievements.size()), "label": "OS27_ACHIEVEMENTS_DONE", "tone": DesignTokens.REWARD})
		GameResultLayout.rewards_row(details, rewards)
		if _result_session.double_score_used:
			var breakdown := Label.new()
			breakdown.text = tr("OS27_SCORE_BREAKDOWN") % [
				_result_session.raw_score, _result_session.bonus_score(), _result_session.display_score(),
			]
			breakdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			breakdown.add_theme_font_size_override("font_size", GameResultLayout.BODY)
			breakdown.add_theme_color_override("font_color", DesignTokens.REWARD)
			details.add_child(breakdown)
	_build_rewarded_actions(details)
	var again := ArcadeButton.new()
	again.text = "OS27_PLAY_AGAIN"
	again.primary = true
	again.pressed.connect(_restart)
	details.add_child(again)
	_style_play(again, &"restart", 168, 58)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 16)
	details.add_child(navigation)
	_action(navigation, "OS27_CHANGE_MODE", &"settings", _leave_to_modes)
	_action(navigation, "OS27_MAIN_MENU", &"home", _leave_to_menu)
	MonetizationService.preload_game_over_rewarded()
	var first_presentation: bool = FeedbackService.results(result_token, record, failure_reason)
	if first_presentation and run_configuration != null and (_result_session == null or _result_session.finalized):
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


func _build_rewarded_actions(parent: Container) -> void:
	if _result_session == null or _result_session.finalized:
		return
	var continue_ok: bool = ResultSessionService.offer_continue_eligible(_result_session)
	var double_ok: bool = ResultSessionService.offer_double_eligible(_result_session)
	if not continue_ok and not double_ok:
		return
	if continue_ok:
		var continue_ready: bool = MonetizationService.game_over_rewarded_ready(MonetizationService.PLACEMENT_GAME_OVER_CONTINUE)
		GameResultLayout.rewarded_action(parent, "OS27_WATCH_CONTINUE",
			tr("OS27_CONTINUE_BODY") % _result_session.raw_score, Color("#8B5CF6"),
			_on_continue_ad, continue_ready, false)
	if double_ok:
		var double_ready: bool = MonetizationService.game_over_rewarded_ready(MonetizationService.PLACEMENT_GAME_OVER_DOUBLE_SCORE)
		GameResultLayout.rewarded_action(parent, "OS27_WATCH_DOUBLE",
			tr("OS27_DOUBLE_BODY") % [_result_session.raw_score, _result_session.raw_score * 2], Color("#FBBF24"),
			_on_double_ad, double_ready, false)


func _on_continue_ad() -> void:
	if _reward_busy or _result_session == null:
		return
	_reward_busy = true
	if not ResultSessionService.begin_rewarded_action(&"continue", _result_session):
		_reward_busy = false


func _on_double_ad() -> void:
	if _reward_busy or _result_session == null:
		return
	_reward_busy = true
	if not ResultSessionService.begin_rewarded_action(&"double_score", _result_session):
		_reward_busy = false


func _leave_to_modes() -> void:
	ResultSessionService.finalize_if_needed(_result_session)
	SceneRouter.modes()


func _leave_to_menu() -> void:
	ResultSessionService.finalize_if_needed(_result_session)
	SceneRouter.menu()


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
	var score: int = _result_session.raw_score if _result_session != null else run_score
	if run_configuration != null and run_configuration.daily_challenge != null:
		return previous_best >= 0 and score > previous_best and failure_reason == &"DAILY_CHALLENGE_COMPLETE"
	return run_configuration != null and run_configuration.snapshot().record_eligible \
		and previous_best >= 0 and score > previous_best


func _refresh_scores() -> void:
	if _version_label != null:
		var version: String = str(ProjectSettings.get_setting("application/config/version", ""))
		_version_label.text = tr("APP_VERSION") % (version if not version.is_empty() else "1.0")
	if _score_label != null:
		if run_configuration != null and run_configuration.daily_challenge != null and run_performance != null:
			_refresh_daily_result()
			return
		var shown: int = _result_session.display_score() if _result_session != null else run_score
		_score_label.text = str(shown)
	if page == Page.SETTINGS or page == Page.GAME_OVER:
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
	ResultSessionService.finalize_if_needed(_result_session)
	SceneRouter.play(run_configuration)


func _set_language(index: int) -> void:
	SettingsService.set_language("tr" if index == 1 else "en")


func _set_practice(enabled: bool) -> void:
	SettingsService.adaptive_practice = enabled


func _play_mode() -> void:
	SceneRouter.play()

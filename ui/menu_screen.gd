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
var _daily_body: VBoxContainer
var _mode_chips: HBoxContainer
var _stat_grid: GridContainer
var _reward_row: HBoxContainer
var _result_session: ResultSession
var _reward_busy: bool = false
var _leaving: bool = false
var _rewarded_box: VBoxContainer
var _home: HomeView
var _home_scroll: ScrollContainer
const HOME_GLOW_ROOM: float = 5.0
const HOME_MAX_WIDTH: float = 460.0


func _ready() -> void:
	super()
	match page:
		Page.MENU:
			_build_menu()
		Page.GAME_OVER:
			_build_game_over()
		Page.SETTINGS:
			pass # Settings moved to SettingsScreen (scenes/settings.tscn); the value stays for saved scene ints.
	_refresh_scores()


## OS-35 premium Home (ui/home/home_view.gd); game over keeps its own builder below.
func _build_menu() -> void:
	var backdrop := PremiumBackdrop.new(&"home")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.visible = not SettingsService.high_contrast
	_mode = SceneRouter.preferred_configuration().mode_id
	content.add_theme_constant_override("separation", 0)
	_home = HomeView.new(_play_mode)
	# The player toolbar stays fixed; only the cards below it scroll.
	var toolbar := MarginContainer.new()
	toolbar.name = "HomeToolbar"
	toolbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toolbar.add_child(_home.header)
	content.add_child(toolbar)
	_home_scroll = ScrollContainer.new()
	_home_scroll.name = "HomeScroll"
	_home_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_home_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_home_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	content.add_child(_home_scroll)
	var pad := MarginContainer.new()
	pad.name = "GlowRoom"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_scroll.add_child(pad)
	pad.add_child(_home)
	_home_scroll.resized.connect(_fit_home.bind(pad, toolbar))
	# OS-40: permission explainer only after three completed games (never on first launch).
	NotificationService.maybe_prompt.call_deferred(&"games", self)


## Content stays readable on tablets (max width) and keeps room for the cards' glow inside the scroll clip.
func _fit_home(pad: MarginContainer, toolbar: MarginContainer) -> void:
	var glow: int = ArenaPremiumTheme.px(HOME_GLOW_ROOM)
	var side: int = glow + int(maxf(0.0, _home_scroll.size.x - ArenaPremiumTheme.px(HOME_MAX_WIDTH)) * 0.5)
	for host: MarginContainer in [pad, toolbar]:
		host.add_theme_constant_override("margin_left", side)
		host.add_theme_constant_override("margin_right", side)
	toolbar.add_theme_constant_override("margin_bottom", glow)
	pad.add_theme_constant_override("margin_top", glow)
	pad.add_theme_constant_override("margin_bottom", glow)
	# Wrapped labels report their real height only after the width pass, so fit once layout settles.
	_home.fit_height.call_deferred(_home_scroll.size.y - glow * 2)


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	if page != Page.MENU:
		return
	var edge: int = ArenaPremiumTheme.px(ArenaPremiumTheme.PAD_H - HOME_GLOW_ROOM)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(6) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", ArenaPremiumTheme.px(6) + ceili(maxf(0, bounds.end.y - safe.end.y)))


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


func _build_daily_result() -> void:
	GameModesKit.neon_background(self)
	var page_margin := MarginContainer.new()
	page_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, ArenaPremiumTheme.px(16) - INSET)
	page_margin.add_theme_constant_override("margin_left", side)
	page_margin.add_theme_constant_override("margin_right", side)
	content.add_child(page_margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", ArenaPremiumTheme.px(GameResultLayout.GAP))
	page_margin.add_child(page)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	_daily_body = VBoxContainer.new()
	_daily_body.name = "DailyResultBody"
	_daily_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_daily_body.add_theme_constant_override("separation", ArenaPremiumTheme.px(10))
	scroll.add_child(_daily_body)
	# _score_label marks the result as built for _refresh_scores; the visible score lives in the hero pill.
	_score_label = Label.new()
	var footer := VBoxContainer.new()
	footer.name = "ResultActions"
	footer.add_theme_constant_override("separation", ArenaPremiumTheme.px(GameResultLayout.GAP))
	page.add_child(footer)
	GameResultLayout.play_again(footer, "OS27_PLAY_AGAIN", &"restart", _restart)
	var menu: NeonButton = GameModesKit.secondary_button("OS27_MAIN_MENU", &"home")
	menu.name = "Action_OS27_MAIN_MENU"
	menu.pressed.connect(SceneRouter.menu)
	footer.add_child(menu)
	FeedbackService.results(result_token, is_new_record(), failure_reason)


func _refresh_daily_result() -> void:
	if not is_instance_valid(_daily_body):
		return
	for child: Node in _daily_body.get_children():
		_daily_body.remove_child(child)
		child.queue_free()
	var T := ArenaPremiumTheme
	var challenge: DailyChallenge = run_configuration.daily_challenge
	var body := _daily_body
	var badge: TextureRect = GameResultLayout.art_icon("st_calendar", 36)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(badge)
	var title: Label = T.label(body, "DAILY_RESULT_TITLE", 30.0, T.GM_TEXT, 1.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	var subtitle: Label = T.label(body, "DAILY_RESULT_SUBTITLE", 17.0, T.GM_TEXT_SECONDARY, 0.7)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(subtitle)
	# Score hero: star + "8 / 10" in a glowing pill.
	var hero := GradientCard.new(T.gm_card(T.GM_NEON_PURPLE, T.GM_CYAN, 0.35, 40.0), Vector4(28, 12, 28, 12))
	hero.name = "DailyScore"
	hero.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(hero)
	var hero_row := HBoxContainer.new()
	hero_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_row.add_theme_constant_override("separation", T.px(16))
	hero.content.add_child(hero_row)
	hero_row.add_child(GameResultLayout.art_icon("st_star", 48))
	var score: Label = T.label(hero, tr("PROG_DAILY_ROUND") % [run_score, DailyChallenge.ROUND_COUNT], 50.0, T.GM_GOLD, 1.0)
	score.name = "Score"
	score.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ArcadeTypography.use_tabular(score)
	hero_row.add_child(score)
	_score_label.text = score.text
	if failure_reason != &"DAILY_CHALLENGE_COMPLETE" and not failure_reason.is_empty():
		var reason: Label = T.label(body, tr(failure_reason), 14.0, T.GM_PINK)
		reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reason.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		body.add_child(reason)
	# Date and round time strip.
	var info := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_BORDER, 0.0, 22.0), Vector4(14, 10, 14, 10))
	info.name = "DailyInfo"
	body.add_child(info)
	var info_row := HBoxContainer.new()
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.alignment = BoxContainer.ALIGNMENT_CENTER
	info_row.add_theme_constant_override("separation", T.px(10))
	info.content.add_child(info_row)
	_daily_info_item(info_row, "st_calendar", tr("PROG_CHALLENGE_DATE") % challenge.date)
	var divider := VSeparator.new()
	divider.modulate = Color(T.GM_BORDER, 0.9)
	info_row.add_child(divider)
	_daily_info_item(info_row, "st_stopwatch", tr("DAILY_ROUND_TIME") % tr(RoundDuration.label_key(challenge.duration_ms)))
	# Won / failed rounds.
	var tally := HBoxContainer.new()
	tally.name = "DailyTally"
	tally.add_theme_constant_override("separation", T.px(12))
	body.add_child(tally)
	_daily_tally_card(tally, "st_check", "DAILY_ROUNDS_WON", run_score, T.GM_MINT)
	_daily_tally_card(tally, "st_cross", "DAILY_ROUNDS_LOST", run_performance.failed_rounds, T.GM_PINK)
	# Details list.
	var record: int = int(ProgressionService.progression.data["daily_challenges"].get(challenge.id, -1))
	var reward_key: String = "DAILY_REWARD_NONE"
	var reward_tone: Color = T.GM_TEXT
	if run_performance.progression_first_daily:
		reward_key = "DAILY_REWARD_EARNED"
		reward_tone = T.GM_MINT
	elif ProgressionService.progression.data["reward_ledger"].has("daily:%s:completion" % challenge.date):
		reward_key = "DAILY_REWARD_EARLIER"
	var achievements: PackedStringArray = []
	for id: String in run_performance.progression_achievements:
		achievements.append(tr(id + "_TITLE"))
	var list := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_PURPLE, 0.08, 20.0), Vector4(16, 6, 16, 6))
	list.name = "DailyDetails"
	body.add_child(list)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 0)
	list.content.add_child(rows)
	var specs: Array[Array] = [
		["st_trophy", "DAILY_ROW_RECORD", tr("PROG_DAILY_ROUND") % [record, DailyChallenge.ROUND_COUNT] if record >= 0 else tr("DAILY_NO_RECORD"), T.GM_TEXT, ""],
		["st_level", "DAILY_ROW_XP", "+%d XP" % run_performance.progression_xp, T.GM_MINT, ""],
		["st_crown", "DAILY_ROW_REWARD", tr(reward_key), reward_tone, ""],
		["st_target", "DAILY_ROW_MISSIONS", str(run_performance.progression_missions), T.GM_TEXT, ""],
		["st_medal", "DAILY_ROW_ACHIEVEMENTS", str(achievements.size()), T.GM_TEXT, ", ".join(achievements)],
	]
	for index: int in specs.size():
		if index > 0:
			var line := HSeparator.new()
			line.modulate = Color(T.GM_BORDER, 0.8)
			rows.add_child(line)
		_daily_detail_row(rows, specs[index])


func _daily_info_item(parent: Container, icon: String, text: String) -> void:
	parent.add_child(GameResultLayout.art_icon(icon, 22))
	var label: Label = ArenaPremiumTheme.label(parent, text, 15.0, ArenaPremiumTheme.GM_TEXT)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	parent.add_child(label)


func _daily_tally_card(parent: Container, icon: String, key: String, value: int, tone: Color) -> void:
	var T := ArenaPremiumTheme
	var card := GradientCard.new(T.gm_card(tone, tone.darkened(0.45), 0.18, 18.0), Vector4(14, 12, 14, 12))
	card.name = "Tally_" + key
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	var glyph: TextureRect = GameResultLayout.art_icon(icon, 40)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	var caption: Label = T.label(card, key, 14.0, T.GM_TEXT_SECONDARY)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(caption)
	var number: Label = T.label(card, str(value), 26.0, T.GM_TEXT, 1.0)
	number.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ArcadeTypography.use_tabular(number)
	column.add_child(number)


## spec: [art icon, label key, value text, value color, optional subline].
func _daily_detail_row(parent: Container, spec: Array) -> void:
	var T := ArenaPremiumTheme
	var row := HBoxContainer.new()
	row.name = "Row_" + str(spec[1])
	row.custom_minimum_size.y = T.px(44)
	row.add_theme_constant_override("separation", T.px(14))
	parent.add_child(row)
	var glyph: TextureRect = GameResultLayout.art_icon(str(spec[0]), 26)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	var caption: Label = T.label(row, str(spec[1]), 15.0, T.GM_TEXT)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(caption)
	if not str(spec[4]).is_empty():
		var sub: Label = T.label(row, str(spec[4]), 13.0, T.GM_TEXT_MUTED)
		sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(sub)
	var value: Label = T.label(row, str(spec[2]), 16.0, spec[3], 1.0)
	value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)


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
	if _result_session != null and (_result_session.result_token != result_token or _result_session.raw_score != run_score):
		_result_session = null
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
	GameModesKit.neon_background(self)
	var page_margin := MarginContainer.new()
	page_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, ArenaPremiumTheme.px(16) - INSET)
	page_margin.add_theme_constant_override("margin_left", side)
	page_margin.add_theme_constant_override("margin_right", side)
	content.add_child(page_margin)
	# Details scroll; the replay actions stay pinned below them so they are always on screen.
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", ArenaPremiumTheme.px(GameResultLayout.GAP))
	page_margin.add_child(page)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	page.add_child(scroll)
	var footer := VBoxContainer.new()
	footer.name = "ResultActions"
	footer.add_theme_constant_override("separation", ArenaPremiumTheme.px(GameResultLayout.GAP))
	page.add_child(footer)
	var details := VBoxContainer.new()
	details.name = "ResultBody"
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", ArenaPremiumTheme.px(GameResultLayout.GAP))
	scroll.add_child(details)
	_score_label = GameResultLayout.hero(details, record, display_score, failure_reason, mode_key, duration_key, best_text)
	_mode_chips = HBoxContainer.new()
	_stat_grid = GridContainer.new()
	_reward_row = HBoxContainer.new()
	var stats: Array[Dictionary] = []
	if run_performance != null:
		stats.append({"icon": "st_bars", "value": run_performance.highest_difficulty, "label": "OS27_HIGHEST_LEVEL", "tone": ArenaPremiumTheme.GM_CYAN})
		stats.append({"icon": "st_flame", "value": run_performance.longest_streak, "label": "OS27_LONGEST_STREAK", "tone": ArenaPremiumTheme.GM_CYAN})
		var reaction: String = "—" if run_performance.average_reaction_ms < 0 else tr("OS27_REACTION_MS") % run_performance.average_reaction_ms
		stats.append({"icon": "st_stopwatch", "value": reaction, "label": "OS27_AVG_REACTION", "tone": ArenaPremiumTheme.GM_CYAN})
		GameResultLayout.stats_row(details, stats)
		for stat: Array in _mode_stats(_result_session.mode_id):
			var stat_label := ArenaPremiumTheme.label(details, tr(stat[0]) % stat[1], 13, ArenaPremiumTheme.GM_TEXT_MUTED)
			stat_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			stat_label.accessibility_name = stat_label.text
			stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			details.add_child(stat_label)
		var rewards: Array[Dictionary] = []
		if run_performance.progression_xp > 0:
			rewards.append({"icon": "st_play", "value": "+%d XP" % run_performance.progression_xp, "label": "OS27_XP_EARNED", "tone": ArenaPremiumTheme.GM_MINT, "ratio": 1.2})
		if run_performance.progression_missions > 0:
			rewards.append({"icon": "st_check", "value": str(run_performance.progression_missions), "label": "OS27_MISSIONS_DONE", "tone": ArenaPremiumTheme.GM_MINT})
		if not run_performance.progression_achievements.is_empty():
			rewards.append({"icon": "st_star", "value": str(run_performance.progression_achievements.size()), "label": "OS27_ACHIEVEMENTS_DONE", "tone": ArenaPremiumTheme.GM_GOLD})
		GameResultLayout.rewards_row(details, rewards)
		if _result_session.double_score_used:
			var breakdown := Label.new()
			breakdown.text = tr("OS27_SCORE_BREAKDOWN") % [
				_result_session.raw_score, _result_session.bonus_score(), _result_session.display_score(),
			]
			breakdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			breakdown.add_theme_font_size_override("font_size", ArenaPremiumTheme.px(14))
			breakdown.add_theme_color_override("font_color", ArenaPremiumTheme.GM_GOLD)
			details.add_child(breakdown)
	_build_rewarded_actions(details)
	GameResultLayout.play_again(footer, "OS27_PLAY_AGAIN", &"restart", _restart)
	GameResultLayout.secondary_pair(footer, ["OS27_CHANGE_MODE", &"settings", _leave_to_modes],
		["OS27_MAIN_MENU", &"home", _leave_to_menu])
	MonetizationService.preload_game_over_rewarded()
	var first_presentation: bool = FeedbackService.results(result_token, record, failure_reason)
	if first_presentation and run_configuration != null and (_result_session == null or _result_session.finalized):
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			if is_inside_tree():
				_show_interstitial())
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
	_rewarded_box = VBoxContainer.new()
	_rewarded_box.name = "RewardedActions"
	_rewarded_box.add_theme_constant_override("separation", ArenaPremiumTheme.px(8))
	parent.add_child(_rewarded_box)
	_fill_rewarded_actions()
	OnlineService.live_ad_policy_changed.connect(_on_rewarded_policy_changed)
	# Ready/loading/unavailable follow the ad lifecycle without rebuilding the whole result screen.
	var provider: AdProvider = MonetizationService.ad_provider
	if provider != null and not provider.ad_event.is_connected(_on_rewarded_ad_event):
		provider.ad_event.connect(_on_rewarded_ad_event)


func _fill_rewarded_actions() -> void:
	if not is_instance_valid(_rewarded_box) or _result_session == null or _result_session.finalized:
		return
	for child: Node in _rewarded_box.get_children():
		_rewarded_box.remove_child(child)
		child.queue_free()
	var retry := func() -> void: MonetizationService.retry_rewarded(MonetizationService.PLACEMENT_GAME_OVER_CONTINUE)
	if ResultSessionService.offer_continue_eligible(_result_session):
		var state: String = MonetizationService.rewarded_state(MonetizationService.PLACEMENT_GAME_OVER_CONTINUE)
		GameResultLayout.rewarded_action(_rewarded_box, "OS27_WATCH_CONTINUE",
			tr("OS27_CONTINUE_BODY") % _result_session.raw_score, ArenaPremiumTheme.GM_NEON_PURPLE,
			_on_continue_ad, state == "ready", state == "loading", retry)
	if ResultSessionService.offer_double_eligible(_result_session):
		var state: String = MonetizationService.rewarded_state(MonetizationService.PLACEMENT_GAME_OVER_DOUBLE_SCORE)
		GameResultLayout.rewarded_action(_rewarded_box, "OS27_WATCH_DOUBLE",
			tr("OS27_DOUBLE_BODY") % [_result_session.raw_score, _result_session.raw_score * 2], Color("#F5B70A"),
			_on_double_ad, state == "ready", state == "loading", retry)
	_rewarded_box.visible = _rewarded_box.get_child_count() > 0


func _on_rewarded_policy_changed() -> void:
	if not _reward_busy:
		_fill_rewarded_actions()


func _on_rewarded_ad_event(result: AdResult) -> void:
	if result != null and result.format == AdFormat.Value.REWARDED \
			and result.event_type in [&"AD_LOADED", &"AD_LOAD_FAILED"] and not _reward_busy:
		_fill_rewarded_actions()


func _exit_tree() -> void:
	var provider: AdProvider = MonetizationService.ad_provider
	if provider != null and provider.ad_event.is_connected(_on_rewarded_ad_event):
		provider.ad_event.disconnect(_on_rewarded_ad_event)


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


func handle_back() -> void:
	if page == Page.GAME_OVER:
		_leave_to_menu()
	else:
		super()


func leave_by_navigation(next: Callable) -> void:
	if page == Page.GAME_OVER:
		_leave_result(next)
	else:
		super(next)


func _leave_to_modes() -> void:
	_leave_result(SceneRouter.modes)


func _leave_to_menu() -> void:
	_leave_result(SceneRouter.menu)


## The interstitial waits for this point while continue/double is on offer: the run only counts once it is final.
func _leave_result(next: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	ResultSessionService.finalize_if_needed(_result_session)
	_show_interstitial()
	if MonetizationService.fullscreen != null and MonetizationService.fullscreen.is_active():
		await MonetizationService.fullscreen.presentation_finished
		if not is_inside_tree():
			return
	_leaving = false
	next.call()


func _show_interstitial() -> void:
	if run_configuration != null:
		MonetizationService.show_game_over_interstitial("daily" if run_configuration.daily_challenge != null \
			else String(run_configuration.mode_id), not failure_reason.is_empty())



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



func _restart() -> void:
	_leave_result(SceneRouter.play.bind(run_configuration))




func _play_mode() -> void:
	SceneRouter.play()

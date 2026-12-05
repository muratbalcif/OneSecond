extends SafeScreen

const ACHIEVEMENT_CATEGORIES: Array[String] = ["first_steps", "reflex_mastery", "correct_streaks",
	"classic_mastery", "mode_exploration", "duration_mastery", "daily_challenges",
	"weekly_challenges", "player_progression", "playing_consistency"]
const RARITIES: Array[String] = ["common", "rare", "epic", "legendary"]
const AVATARS: Array[String] = ["avatar_default", "avatar_neon", "avatar_sunrise"]
const PAGE_SIZE: int = 10

var page: StringName = &"dashboard"
var _body: VBoxContainer
var _scroll: ScrollContainer
var _duration_ms: int
var _daily_action: Button
var _daily_status: Label
var _category: int = 0
var _rarity: int = 0
var _state: int = 0
var _achievement_page: int = 0
var _achievement_detail: Dictionary
var _toast: Label
var _toast_tween: Tween
var _toast_priority: int
var _xp_meter: ProgressBar
var _xp_level: int = 0
var _toast_timeout: Timer
var _toast_chest: RewardChest
var _claiming_chest: bool
var _mission_tab: StringName = &"daily"
var _reward_tab: StringName = &"milestones"
var _reset_label: Label
var _glow_pad: MarginContainer
var _backdrop: PremiumBackdrop


func _ready() -> void:
	super()
	_duration_ms = SaveService.store.round_duration_ms
	if page == &"dashboard":
		_backdrop = PremiumBackdrop.new(&"progression")
		add_child(_backdrop)
		move_child(_backdrop, _background.get_index() + 1)
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		refresh_cosmetic_background()
		content.add_theme_constant_override("separation", ArenaPremiumTheme.px(4))
		ProgressionDashboardView.header(content, handle_back)
	else:
		header("PROG_" + String(page).to_upper(), handle_back, "ACTION_MENU" if page == &"dashboard" else "PROG_DASHBOARD")
	_toast = label("", DesignTokens.CAPTION, DesignTokens.REWARD)
	_toast.hide()
	_toast_chest = RewardChest.new()
	_toast_chest.hide()
	content.add_child(_toast_chest)
	_toast_timeout = Timer.new()
	_toast_timeout.one_shot = true
	_toast_timeout.timeout.connect(_clear_toast)
	add_child(_toast_timeout)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	content.add_child(_scroll)
	if page == &"dashboard":
		# Inner room so the cards' neon glow is not cut by the scroll clip.
		_glow_pad = MarginContainer.new()
		_glow_pad.name = "GlowRoom"
		_glow_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glow_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_glow_pad)
		_scroll.resized.connect(_fit_dashboard_width)
		_scroll.resized.connect(_fit_dashboard_height)
	ProgressionService.changed.connect(_refresh)
	if page in [&"missions", &"weekly"]:
		var ticker := Timer.new()
		ticker.timeout.connect(_update_reset)
		add_child(ticker)
		ticker.start(1.0)
	ProgressionService.presented.connect(_present)
	SettingsService.changed.connect(_refresh)
	_refresh()


func handle_back() -> void:
	if not _achievement_detail.is_empty():
		_achievement_detail.clear()
		_refresh()
	elif page == &"dashboard":
		SceneRouter.menu()
	else:
		SceneRouter.progression()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_scroll):
		_refresh.call_deferred()


func _refresh() -> void:
	var previous_xp: int = int(_xp_meter.value) if is_instance_valid(_xp_meter) else -1
	var previous_level: int = _xp_level
	var scroll_y: int = _scroll.scroll_vertical
	if is_instance_valid(_body):
		_body.get_parent().remove_child(_body)
		_body.queue_free()
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",
		ArenaPremiumTheme.px(7.5) if page == &"dashboard" else 24)
	(_glow_pad if is_instance_valid(_glow_pad) else _scroll as Node).add_child(_body)
	match page:
		&"dashboard": _dashboard()
		&"daily": _daily()
		&"weekly": _weekly()
		&"missions": _missions()
		&"achievements": _achievements()
		&"profile": _profile()
		&"rewards": _rewards()
	ButtonFeedback.attach_tree(_body, FeedbackService.ui_click, _reduce_motion)
	_scroll.set_deferred("scroll_vertical", scroll_y)
	if is_instance_valid(_xp_meter) and previous_xp >= 0 and not _reduce_motion() and (
			int(_xp_meter.value) > previous_xp or _xp_level > previous_level):
		var target: float = _xp_meter.value
		_xp_meter.value = 0 if _xp_level > previous_level else previous_xp
		_xp_meter.create_tween().tween_property(_xp_meter, "value", target, 0.3)


func _dashboard() -> void:
	_xp_meter = ProgressionDashboardView.build(_body)
	_xp_level = ProgressionService.progression.level()
	_fit_dashboard_height.call_deferred()


func _fit_dashboard_height() -> void:
	if page != &"dashboard" or not is_instance_valid(_body) or _body.get_child_count() < 7:
		return
	var rows: Array = _body.get_children().slice(2)
	ArenaPremiumTheme.fit_tall(_body, _scroll.size.y - ArenaPremiumTheme.px(10), Vector2(7.5, 12), [
		[[_body.get_child(0)], 112, 122], [[_body.get_child(1)], 118, 130]]
		+ rows.map(func(row: Node) -> Array: return [[row], 44, 50]))


## Tablets keep the phone composition centered; the pad doubles as glow room.
func _fit_dashboard_width() -> void:
	var side: int = ArenaPremiumTheme.px(5) + int(maxf(0.0, _scroll.size.x - 1180.0) * 0.5)
	for edge: String in ["left", "right"]:
		_glow_pad.add_theme_constant_override("margin_" + edge, side)
	for edge: String in ["top", "bottom"]:
		_glow_pad.add_theme_constant_override("margin_" + edge, ArenaPremiumTheme.px(5))


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	if page != &"dashboard":
		return
	var edge: int = ArenaPremiumTheme.px(ArenaPremiumTheme.PAD_H - 5.0)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(6) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", ArenaPremiumTheme.px(6) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func refresh_cosmetic_background() -> void:
	super()
	if is_instance_valid(_backdrop):
		_backdrop.visible = not SettingsService.high_contrast
		_backdrop.sync_motion()


func _done(objectives: Array[Dictionary]) -> int:
	return objectives.filter(func(item: Dictionary) -> bool: return item["completed"]).size()


## Tappable destination card; a negative progress hides the counter and meter.
func _nav_card(art: String, key: String, progress: int, target: int, tone: Color, run: Callable) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _mission_panel(Color("#1A1F33"), Color(tone, 0.4), 32))
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(_mission_art(art, 88))
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 10)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lines)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(heading)
	var title: Label = ProgressionWidgets.text(heading, key, 38)
	title.add_theme_font_override("font", _bold(title))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if progress >= 0:
		var count: Label = ProgressionWidgets.text(heading, tr("PROG_COUNTER") % [progress, target], 30)
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		count.add_theme_color_override("font_color", tone)
		var meter: ProgressBar = ProgressionWidgets.meter(lines, progress, target)
		(meter.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = tone
	var chevron := TextureRect.new()
	chevron.texture = ArcadeIcons.texture(&"back")
	chevron.flip_h = true
	chevron.custom_minimum_size = Vector2(44, 44)
	chevron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chevron.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chevron.modulate = DesignTokens.TEXT_SECONDARY
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chevron)
	_overlay_button(card, key, run)


## Full-card hit area that keeps its key as text for accessibility and tests while the card draws the content.
func _overlay_button(card: Control, key: String, run: Callable) -> Button:
	var hit := Button.new()
	hit.text = key
	hit.flat = true
	for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus", "_disabled"]:
		hit.add_theme_color_override("font%s_color" % state, Color.TRANSPARENT)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var press := StyleBoxFlat.new()
	press.bg_color = Color(1, 1, 1, 0.05)
	press.set_corner_radius_all(32)
	for state: StringName in [&"hover", &"pressed", &"hover_pressed"]:
		hit.add_theme_stylebox_override(state, press)
	hit.pressed.connect(run)
	card.add_child(hit)
	return hit


func _identity(parent: Container) -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var profile: Dictionary = domain.data["profile"]
	var card: VBoxContainer = ProgressionWidgets.card(parent)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	card.add_child(row)
	ProgressionWidgets.avatar(row, profile["avatar_id"])
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	var display_name: String = profile["display_name"]
	ProgressionWidgets.text(lines, display_name if not display_name.is_empty() else tr("PROG_LOCAL_PLAYER"),
		DesignTokens.HEADING).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var level: Dictionary = domain.level_progress()
	ProgressionWidgets.text(lines, tr("PROG_LEVEL") % level["level"])
	ProgressionWidgets.text(card, tr("PROG_XP_TOTAL") % level["total_xp"])
	_xp_meter = ProgressionWidgets.meter(card, int(level["earned"]), int(level["required"]))
	_xp_level = int(level["level"])
	ProgressionWidgets.text(card, tr("PROG_XP_REMAINING") % level["remaining"] if int(level["required"]) > 0
		else tr("PROG_LEVEL_MAX"))
	ProgressionWidgets.text(card, tr("PROG_CURRENT_STREAK") % profile["current_daily_streak"])


func _daily() -> void:
	ProgressionWidgets.text(_body, tr("PROG_DAILY_RULES") % DailyChallenge.ROUND_COUNT)
	ProgressionWidgets.text(_body, "PROG_LOCAL_RECORDS", DesignTokens.CAPTION)
	ProgressionWidgets.text(_body, "SELECT_DURATION")
	var durations := DurationSelector.new()
	durations.selected_ms = _duration_ms
	durations.duration_changed.connect(_set_duration)
	_body.add_child(durations)
	_daily_status = ProgressionWidgets.text(ProgressionWidgets.card(_body), "")
	_daily_action = ProgressionWidgets.action(_body, "ACTION_PLAY", _start_daily, true)
	_update_daily()


func _today() -> DailyChallenge:
	var now: int = ProgressionService.clock.now()
	return DailyChallenge.new(ProgressionClock.day(now), _duration_ms, not SettingsService.one_handed)


func _set_duration(value: int) -> void:
	_duration_ms = value
	_update_daily()


func _update_daily() -> void:
	var challenge: DailyChallenge = _today()
	var data: Dictionary = ProgressionService.progression.data
	var score: int = int(data["daily_challenges"].get(challenge.id, -1))
	var reset: String = ProgressionClock.day(ProgressionClock.next_day(ProgressionService.clock.now()))
	var completed: bool = data["reward_ledger"].has("daily:%s:completion" % challenge.date)
	var rolled_back: bool = ProgressionClock.day_index(ProgressionService.clock.now()) \
		< int(data["clock_state"]["day_index"])
	var lines: PackedStringArray = [
		tr("PROG_CHALLENGE_DATE") % challenge.date,
		tr("PROG_DAILY_BEST") % score if score >= 0 else tr("PROG_NO_DAILY_RECORD"),
	]
	if completed:
		lines.append(tr("PROG_DAILY_AWARDED"))
	elif rolled_back:
		lines.append(tr("PROG_CLOCK_ROLLBACK"))
	else:
		lines.append(tr("PROG_DAILY_AVAILABLE") % ProgressionCatalog.RULES.daily_completion_xp)
	lines.append(tr("PROG_UTC_RESET") % reset)
	_daily_status.text = "\n".join(lines)
	_daily_action.text = "ACTION_RESTART" if score >= 0 else "ACTION_PLAY"


func _start_daily() -> void:
	SceneRouter.play(_today().configuration())


func _weekly() -> void:
	var now: int = ProgressionService.clock.now()
	var domain: PlayerProgression = ProgressionService.progression
	var period: Dictionary = domain.data["weekly_challenge"]
	var week_id: String = String(period.get("id", "")).get_slice(":", 1)
	var objectives: Array[Dictionary] = domain.weekly_objectives()
	var completed: int = _done(objectives)
	var hero := PanelContainer.new()
	var style: StyleBoxFlat = _mission_panel(Color("#221D3E"), Color("#8E6BFF"), 40)
	style.set_content_margin_all(28)
	hero.add_theme_stylebox_override("panel", style)
	_body.add_child(hero)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 18)
	hero.add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	stack.add_child(row)
	row.add_child(_mission_art("res://assets/missions/calendar.svg", 112))
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 10)
	row.add_child(lines)
	var title: Label = ProgressionWidgets.text(lines, "PROG_WEEKLY", 44)
	title.add_theme_font_override("font", _bold(title))
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 10)
	lines.add_child(pills)
	ProgressionWidgets.pill(pills, week_id, Color("#B9A2FF"))
	ProgressionWidgets.pill(pills, tr("PROG_XP_REWARD") % ProgressionCatalog.RULES.weekly_completion_xp, DesignTokens.REWARD)
	var clock_row := HBoxContainer.new()
	clock_row.add_theme_constant_override("separation", 10)
	stack.add_child(clock_row)
	clock_row.add_child(_mission_art("res://assets/missions/clock.svg", 40))
	if week_id == ProgressionClock.week(now):
		_reset_label = ProgressionWidgets.text(clock_row, "", 30)
		_reset_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_update_reset()
	else:
		ProgressionWidgets.text(clock_row, "PROG_CLOCK_ROLLBACK", 30).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var progress_row := HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 16)
	stack.add_child(progress_row)
	var meter: ProgressBar = ProgressionWidgets.meter(progress_row, completed, objectives.size())
	meter.custom_minimum_size.y = 24
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(meter.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color("#B9A2FF")
	var count: Label = ProgressionWidgets.text(progress_row, tr("PROG_COUNTER") % [completed, objectives.size()], 32)
	count.autowrap_mode = TextServer.AUTOWRAP_OFF
	count.add_theme_font_override("font", _bold(count))
	if period.get("completed", false):
		_add_claim(stack, period["id"])
	if objectives.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	var unused: Array[String] = []
	for objective: Dictionary in objectives:
		_mission_card(objective, unused, false)
	_nav_card("res://assets/missions/chest.svg", "PROG_REWARDS", -1, 0, Color("#C99BFF"),
		SceneRouter.progression.bind(&"rewards"))


const MISSION_ICONS: Dictionary[String, String] = {
	"PROG_MISSION_CATEGORIES": "target", "PROG_MISSION_MODES": "target", "PROG_MISSION_STREAK": "bolt",
	"PROG_MISSION_SUCCESS": "target", "PROG_MISSION_DAILY": "calendar", "PROG_MISSION_PLAY_MINUTES": "clock",
	"PROG_MISSION_PERSONAL_BEST": "trophy",
}


func _missions() -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var weekly: bool = _mission_tab == &"weekly"
	_tab_row([&"daily", &"weekly"], _mission_tab, func(tab: StringName) -> void: _mission_tab = tab)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	_body.add_child(heading)
	var title: Label = ProgressionWidgets.text(heading, "PROG_WEEKLY_MISSIONS" if weekly else "PROG_DAILY_MISSIONS",
		DesignTokens.HEADING)
	title.add_theme_font_override("font", _bold(title))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.add_child(_mission_art("res://assets/missions/clock.svg", 40))
	_reset_label = ProgressionWidgets.text(heading, "", DesignTokens.CAPTION + 2)
	_reset_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_reset_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_update_reset()
	var objectives: Array[Dictionary] = domain.weekly_missions() if weekly else domain.daily_missions()
	if objectives.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	var claimable: Array[String] = []
	var completed: int = 0
	for objective: Dictionary in objectives:
		completed += 1 if objective["completed"] else 0
		_mission_card(objective, claimable)
	var claim := Button.new()
	claim.text = tr("PROG_CLAIM_ALL_COUNT") % claimable.size()
	claim.custom_minimum_size.y = DesignTokens.TOUCH
	claim.disabled = claimable.is_empty()
	claim.add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
	claim.add_theme_font_override("font", _bold(claim))
	var ready_style := _mission_panel(Color("#1F7A5A"), DesignTokens.PRIMARY, 40)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		claim.add_theme_stylebox_override(state, ready_style)
	claim.add_theme_stylebox_override("disabled", _mission_panel(Color("#2A3045"), Color("#3F4762"), 40))
	claim.pressed.connect(func() -> void:
		if not ProgressionService.claim_all(claimable):
			_show_notice(tr("PROG_UPDATE_FAILED"), 3))
	_body.add_child(claim)
	_completion_card(weekly, completed, objectives.size())


func _tab_row(tabs: Array[StringName], active_tab: StringName, pick: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_body.add_child(row)
	for tab: StringName in tabs:
		var item := Button.new()
		item.text = "PROG_TAB_" + String(tab).to_upper()
		item.custom_minimum_size.y = 112
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		item.add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
		item.add_theme_font_override("font", _bold(item))
		var active: bool = tab == active_tab
		var style := _mission_panel(Color("#173B33") if active else Color("#1A1F33"),
			DesignTokens.PRIMARY if active else Color("#39435E"), 28)
		style.content_margin_left = 8
		style.content_margin_right = 8
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			item.add_theme_stylebox_override(state, style)
		for state: String in ["", "_hover", "_pressed", "_hover_pressed"]:
			item.add_theme_color_override("font%s_color" % state, DesignTokens.PRIMARY if active else DesignTokens.TEXT_PRIMARY)
		item.pressed.connect(func() -> void:
			pick.call(tab)
			_refresh())
		row.add_child(item)


## Weekly challenge objectives share one completion reward, so they omit the per-objective XP chip.
func _mission_card(objective: Dictionary, claimable: Array[String], with_reward: bool = true) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _mission_panel(Color("#1A1F33"), Color("#323A57"), 26))
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	card.add_child(row)
	var key: String = objective["description_key"]
	row.add_child(_mission_art("res://assets/missions/%s.svg" % MISSION_ICONS.get(key, "play"), 80))
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	row.add_child(column)
	var target: int = int(objective["target"])
	var progress: int = mini(target, int(objective["progress"]))
	var text: String = tr(key) % [floori(float(objective.get("parameter", 3000)) / 1000.0), target] \
		if key == "PROG_MISSION_DURATION" else tr(key) % target
	ProgressionWidgets.text(column, text, 32)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	column.add_child(bar)
	var meter: ProgressBar = ProgressionWidgets.meter(bar, progress, target)
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ProgressionWidgets.text(bar, "%d / %d" % [progress, target], 26).autowrap_mode = TextServer.AUTOWRAP_OFF
	if not with_reward:
		if objective["completed"]:
			row.add_child(_mission_art("res://assets/missions/check.svg", 64))
		return
	var transaction: Dictionary = ProgressionService.progression.data["reward_ledger"].get(objective["reward_id"], {})
	var claimed: bool = not transaction.is_empty() and int(transaction.get("claimed_at", 0)) > 0
	var ready: bool = objective["completed"] and not transaction.is_empty() and not claimed
	if ready:
		claimable.append(String(objective["reward_id"]))
	var chip := Button.new()
	chip.icon = load("res://assets/missions/%s.svg" % ("check" if claimed else "xp")) as Texture2D
	chip.expand_icon = false
	chip.add_theme_constant_override("icon_max_width", 36)
	chip.text = tr("PROG_XP_REWARD") % int(objective["xp"])
	chip.disabled = not ready
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.custom_minimum_size.y = 72
	chip.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	chip.add_theme_color_override("font_disabled_color", DesignTokens.TEXT_SECONDARY)
	var chip_style := _mission_panel(Color("#12162A"), DesignTokens.PRIMARY if ready else Color("#323A57"), 36)
	chip_style.content_margin_left = 14
	chip_style.content_margin_right = 18
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		chip.add_theme_stylebox_override(state, chip_style)
	chip.pressed.connect(_claim.bind(String(objective["reward_id"])))
	row.add_child(chip)


func _completion_card(weekly: bool, completed: int, total: int) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _mission_panel(Color("#2A2140"), Color("#B48A3C"), 26))
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	row.add_child(_mission_art("res://assets/missions/chest.svg", 96))
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	var title: Label = ProgressionWidgets.text(column,
		"PROG_WEEKLY_COMPLETION" if weekly else "PROG_DAILY_COMPLETION", DesignTokens.BODY + 2)
	title.add_theme_font_override("font", _bold(title))
	ProgressionWidgets.text(column, "PROG_COMPLETE_ALL_WEEKLY" if weekly else "PROG_COMPLETE_ALL_DAILY",
		DesignTokens.CAPTION + 2).add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	var count := HBoxContainer.new()
	count.add_theme_constant_override("separation", 8)
	column.add_child(count)
	count.add_child(_mission_art("res://assets/missions/xp.svg", 28))
	ProgressionWidgets.text(count, "%d / %d" % [completed, total], DesignTokens.CAPTION + 2).autowrap_mode = \
		TextServer.AUTOWRAP_OFF
	var chest: TextureRect = _mission_art("res://assets/missions/chest.svg", 140)
	chest.modulate.a = 1.0 if total > 0 and completed == total else 0.55
	row.add_child(chest)


func _update_reset() -> void:
	if not is_instance_valid(_reset_label):
		return
	var now: int = ProgressionService.clock.now()
	var weekly: bool = page == &"weekly" or _mission_tab == &"weekly"
	var reset: int = ProgressionClock.next_week(now) if weekly else ProgressionClock.next_day(now)
	var left: int = maxi(0, reset - now)
	@warning_ignore("integer_division")
	var clock: String = "%02d:%02d:%02d" % [left / 3600 % 24, left / 60 % 60, left % 60]
	if left >= 86400:
		clock = tr("PROG_DAYS_CLOCK") % [left / 86400, clock]
	_reset_label.text = tr("PROG_RESETS_IN") % clock


func _mission_panel(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(24)
	return style


func _mission_art(path: String, edge: int) -> TextureRect:
	var art := TextureRect.new()
	art.texture = load(path) as Texture2D
	art.custom_minimum_size = Vector2(edge, edge)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


func _bold(host: Control) -> FontVariation:
	var bold := FontVariation.new()
	bold.base_font = host.get_theme_default_font()
	bold.variation_embolden = 0.8
	return bold


func _show_objectives(objectives: Array[Dictionary], claim_separately: bool = true) -> void:
	if objectives.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	for objective: Dictionary in objectives:
		var row: VBoxContainer = ProgressionWidgets.card(_body)
		var target: int = int(objective["target"])
		var progress: int = mini(target, int(objective["progress"]))
		var key: String = objective["description_key"]
		if key == "PROG_MISSION_DURATION":
			ProgressionWidgets.text(row, tr(key) % [floori(float(objective.get("parameter", 3000)) / 1000.0), target])
		else:
			ProgressionWidgets.text(row, tr(key) % target)
		ProgressionWidgets.meter(row, progress, target)
		var counts: Array = [progress, target, maxi(0, target - progress)]
		if claim_separately:
			counts.append(objective["xp"])
			ProgressionWidgets.text(row, tr("PROG_OBJECTIVE_META") % counts, DesignTokens.CAPTION)
		else:
			ProgressionWidgets.text(row, tr("PROG_OBJECTIVE_COUNTER") % counts, DesignTokens.CAPTION)
		if objective["completed"]:
			if claim_separately:
				_add_claim(row, objective["reward_id"])
			else:
				ProgressionWidgets.text(row, "PROG_COMPLETED", DesignTokens.CAPTION)


func _achievements() -> void:
	var definitions: Array[Dictionary] = ProgressionService.progression.achievements()
	var unlocked: int = definitions.filter(func(item: Dictionary) -> bool: return int(item["unlocked_at"]) > 0).size()
	var percent: int = roundi(100.0 * unlocked / maxf(1.0, definitions.size()))
	if not _achievement_detail.is_empty():
		var detail := AchievementCard.new()
		_body.add_child(detail)
		detail.configure(_achievement_detail, true)
		ProgressionWidgets.action(_body, "PROG_BACK_LIST", handle_back)
		return
	var summary := PanelContainer.new()
	var style: StyleBoxFlat = _mission_panel(Color("#2A2618"), Color(DesignTokens.REWARD, 0.6), 40)
	style.set_content_margin_all(28)
	summary.add_theme_stylebox_override("panel", style)
	_body.add_child(summary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	summary.add_child(row)
	row.add_child(_mission_art("res://assets/missions/trophy.svg", 112))
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 10)
	row.add_child(lines)
	var count: Label = ProgressionWidgets.text(lines, tr("PROG_COUNTER") % [unlocked, definitions.size()], 60,
		DesignTokens.REWARD)
	count.add_theme_font_override("font", _bold(count))
	ProgressionWidgets.text(lines, tr("PROG_ACHIEVEMENT_COUNT") % [unlocked, definitions.size(), percent], 28) \
		.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	var meter: ProgressBar = ProgressionWidgets.meter(lines, unlocked, definitions.size())
	(meter.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = DesignTokens.REWARD

	var categories: Array[String] = ["PROG_ALL_CATEGORIES"]
	for category: String in ACHIEVEMENT_CATEGORIES:
		categories.append("PROG_CATEGORY_" + category.to_upper())
	var rarities: Array[String] = ["PROG_ALL_RARITIES"]
	for rarity: String in RARITIES:
		rarities.append("PROG_RARITY_" + rarity.to_upper())
	_chips(["PROG_ALL_STATES", "PROG_UNLOCKED", "PROG_LOCKED"], [0, 2, 1][_state], func(index: int) -> void:
		_select_state([0, 2, 1][index]))
	_chips(rarities, _rarity, _select_rarity)
	_chips(categories, _category, _select_category)

	var matches: Array[Dictionary] = definitions.filter(_matches)
	if matches.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY_FILTER")
		return
	var last: int = ceili(float(matches.size()) / PAGE_SIZE) - 1
	_achievement_page = clampi(_achievement_page, 0, last)
	var start: int = _achievement_page * PAGE_SIZE
	for index: int in range(start, mini(start + PAGE_SIZE, matches.size())):
		var card := AchievementCard.new()
		_body.add_child(card)
		card.configure(matches[index])
		card.inspected.connect(_inspect)
	if last == 0:
		return
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 16)
	_body.add_child(navigation)
	ProgressionWidgets.action(navigation, "PROG_PREVIOUS", _change_page.bind(-1)).disabled = _achievement_page == 0
	var page_label: Label = ProgressionWidgets.text(navigation, tr("PROG_PAGE_COUNT") % [_achievement_page + 1, last + 1], 30)
	page_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	page_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ProgressionWidgets.action(navigation, "PROG_NEXT", _change_page.bind(1)).disabled = _achievement_page == last


## A side-scrolling row of filter chips; the selected chip is scrolled into view after each rebuild.
func _chips(keys: Array[String], selected: int, pick: Callable) -> void:
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_body.add_child(strip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	strip.add_child(row)
	for index: int in keys.size():
		var active: bool = index == selected
		var chip := Button.new()
		chip.text = keys[index]
		chip.custom_minimum_size.y = 88
		chip.add_theme_font_size_override("font_size", 30)
		if active:
			chip.add_theme_font_override("font", _bold(chip))
		var face := _mission_panel(Color("#173B33") if active else Color("#1A1F33"),
			DesignTokens.PRIMARY if active else Color("#323A57"), 44)
		face.content_margin_left = 28
		face.content_margin_right = 28
		face.content_margin_top = 8
		face.content_margin_bottom = 8
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			chip.add_theme_stylebox_override(state, face)
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			chip.add_theme_color_override("font%s_color" % state, DesignTokens.PRIMARY if active else DesignTokens.TEXT_PRIMARY)
		chip.pressed.connect(pick.bind(index))
		row.add_child(chip)
		if active and index > 0:
			_reveal_chip(strip, chip)


func _reveal_chip(strip: ScrollContainer, chip: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(chip):
		strip.ensure_control_visible(chip)


func _inspect(definition: Dictionary) -> void:
	_achievement_detail = definition.duplicate()
	_scroll.scroll_vertical = 0
	_refresh()


func _change_page(direction: int) -> void:
	_achievement_page += direction
	_scroll.scroll_vertical = 0
	_refresh()


func _select_category(index: int) -> void:
	_category = index
	_change_page(-_achievement_page)


func _select_rarity(index: int) -> void:
	_rarity = index
	_change_page(-_achievement_page)


func _select_state(index: int) -> void:
	_state = index
	_change_page(-_achievement_page)


func _matches(definition: Dictionary) -> bool:
	if _category > 0 and definition["category"] != ACHIEVEMENT_CATEGORIES[_category - 1]:
		return false
	if _rarity > 0 and definition["rarity"] != RARITIES[_rarity - 1]:
		return false
	var unlocked: bool = int(definition["unlocked_at"]) > 0
	return _state == 0 or unlocked == (_state == 2)


func _profile() -> void:
	var data: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = data["profile"]
	_profile_hero(profile)
	# Home mirrors the arcade mockup, so these routes live on the Profile tab.
	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 16)
	_body.add_child(links)
	_profile_link(links, "STATISTICS", &"statistics", DesignTokens.ACCENT, SceneRouter.statistics)
	_profile_link(links, "COS_CUSTOMIZATION_TITLE", &"shop", DesignTokens.REWARD, SceneRouter.customization)
	_profile_link(links, "ACTION_SETTINGS", &"settings", DesignTokens.PRIMARY, SceneRouter.settings)

	var identity: VBoxContainer = _profile_section("PROG_DISPLAY_NAME")
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 16)
	identity.add_child(name_row)
	var edit := LineEdit.new()
	edit.placeholder_text = tr("PROG_OPTIONAL_NAME")
	edit.text = profile["display_name"]
	edit.max_length = 32
	edit.custom_minimum_size.y = DesignTokens.TOUCH - 24
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", 34)
	name_row.add_child(edit)
	var save: Button = ProgressionWidgets.action(name_row, "PROG_SAVE_NAME", _save_name.bind(edit))
	save.custom_minimum_size = Vector2(240, DesignTokens.TOUCH - 24)
	save.size_flags_horizontal = Control.SIZE_SHRINK_END
	save.disabled = true
	edit.text_changed.connect(func(value: String) -> void: save.disabled = value == profile["display_name"])
	edit.text_submitted.connect(func(value: String) -> void:
		if value != profile["display_name"]:
			_save_name(edit))

	var avatars: VBoxContainer = _profile_section("PROG_AVATAR")
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 16)
	avatars.add_child(choices)
	for id: String in AVATARS:
		if id == "avatar_default" or data["cosmetic_entitlements"].has(id):
			_avatar_choice(choices, id, id == profile["avatar_id"])

	var summary: VBoxContainer = _profile_section("PROG_PROFILE_STATS")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	summary.add_child(grid)
	var bold: FontVariation = _bold(grid)
	var icons: Dictionary = {
		"total_completed_runs": &"play", "total_successful_rounds": &"check", "total_failed_rounds": &"target",
		"longest_correct_streak": &"bolt", "longest_daily_streak": &"calendar",
		"completed_daily_challenges": &"calendar", "completed_weekly_challenges": &"trophy",
	}
	for key: String in icons:
		ProgressionWidgets.stat_tile(grid, tr("PROG_PROFILE_" + key.to_upper()), profile[key], icons[key],
			DesignTokens.TEXT_PRIMARY, bold)
	var elapsed: int = floori(float(profile["total_active_playtime_ms"]) / 1000.0)
	ProgressionWidgets.stat_tile(grid, tr("PROG_PLAYTIME"), [floori(float(elapsed) / 60.0), elapsed % 60], &"clock",
		DesignTokens.TEXT_PRIMARY, bold)
	ProgressionWidgets.stat_tile(grid, tr("PROG_ACHIEVEMENT_TOTAL"), data["unlocked_achievements"].size(), &"trophy",
		DesignTokens.REWARD, bold)
	_records()


func _profile_hero(profile: Dictionary) -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var level: Dictionary = domain.level_progress()
	var hero := PanelContainer.new()
	var style: StyleBoxFlat = _mission_panel(Color("#1A1F3A"), Color(DesignTokens.PRIMARY, 0.55), 44)
	style.set_content_margin_all(32)
	style.shadow_color = Color(DesignTokens.PRIMARY, 0.12)
	style.shadow_size = 24
	hero.add_theme_stylebox_override("panel", style)
	_body.add_child(hero)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 20)
	hero.add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	stack.add_child(row)
	var portrait := ProfileAvatar.new()
	portrait.avatar_id = profile["avatar_id"]
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(portrait)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 10)
	row.add_child(lines)
	var display_name: String = profile["display_name"]
	var title := Label.new()
	title.text = display_name if not display_name.is_empty() else tr("PROG_LOCAL_PLAYER")
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_override("font", _bold(title))
	title.add_theme_font_size_override("font_size", 54)
	lines.add_child(title)
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 12)
	lines.add_child(pills)
	ProgressionWidgets.pill(pills, tr("PROG_LEVEL") % level["level"], DesignTokens.ACCENT)
	ProgressionWidgets.pill(pills, tr("PROG_STREAK_DAYS") % profile["current_daily_streak"], DesignTokens.REWARD)
	var totals := HBoxContainer.new()
	stack.add_child(totals)
	var total := Label.new()
	total.text = tr("PROG_XP_TOTAL") % level["total_xp"]
	total.add_theme_font_override("font", _bold(total))
	total.add_theme_font_size_override("font_size", 36)
	total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	totals.add_child(total)
	var remaining := Label.new()
	remaining.text = tr("PROG_XP_REMAINING") % level["remaining"] if int(level["required"]) > 0 else tr("PROG_LEVEL_MAX")
	remaining.add_theme_font_size_override("font_size", 30)
	remaining.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	totals.add_child(remaining)
	_xp_meter = ProgressionWidgets.meter(stack, int(level["earned"]), int(level["required"]))
	_xp_meter.custom_minimum_size.y = 28
	_xp_level = int(level["level"])


func _profile_link(parent: Container, key: String, icon: StringName, tone: Color, run: Callable) -> void:
	var link := Button.new()
	link.text = key
	link.icon = ArcadeIcons.texture(icon)
	link.expand_icon = true
	link.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	link.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	link.add_theme_constant_override("icon_max_width", 64)
	link.add_theme_color_override("icon_normal_color", tone)
	link.add_theme_font_size_override("font_size", 30)
	link.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	link.custom_minimum_size.y = 190
	link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		var face: StyleBoxFlat = _mission_panel(Color("#161B2E") if state == &"normal" else Color("#20263F"),
			Color(tone, 0.5), 32)
		link.add_theme_stylebox_override(state, face)
	link.pressed.connect(run)
	parent.add_child(link)


func _profile_section(key: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _mission_panel(Color("#161B2E"), Color("#2C3452"), 36))
	_body.add_child(card)
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 20)
	card.add_child(section)
	var title := Label.new()
	title.text = key
	title.add_theme_font_override("font", _bold(title))
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	title.add_theme_color_override("font_color", DesignTokens.ACCENT)
	section.add_child(title)
	return section


func _avatar_choice(parent: Container, id: String, selected: bool) -> void:
	var choice := Button.new()
	var label_key: String = "PROG_REWARD_" + id.to_upper()
	choice.accessibility_name = tr("PROG_SELECTED_AVATAR") % tr(label_key) if selected else tr(label_key)
	choice.tooltip_text = choice.accessibility_name
	choice.custom_minimum_size = Vector2(280, 230)
	choice.disabled = selected
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		choice.add_theme_stylebox_override(state, _mission_panel(
			Color("#1F3A35") if selected else Color("#1B2036"),
			DesignTokens.PRIMARY if selected else Color("#2C3452"), 28))
	choice.pressed.connect(_select_avatar.bind(id))
	parent.add_child(choice)
	var face := VBoxContainer.new()
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	choice.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait := ProfileAvatar.new()
	portrait.avatar_id = id
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.add_child(portrait)
	var caption := Label.new()
	caption.text = label_key
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 26)
	caption.add_theme_color_override("font_color", DesignTokens.PRIMARY if selected else DesignTokens.TEXT_SECONDARY)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(caption)


func _save_name(edit: LineEdit) -> void:
	if not ProgressionService.rename_profile(edit.text):
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)


func _select_avatar(id: String) -> void:
	if not ProgressionService.select_avatar(id):
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)


func _records() -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var records: VBoxContainer = _profile_section("PROG_MODE_RECORDS")
	for definition: GameModeDefinition in GameModeRegistry.CATALOG:
		if not definition.record_eligible:
			continue
		var mode: StringName = definition.id
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		records.add_child(row)
		row.add_child(_mission_art("res://assets/modes/icon_%s.svg" % mode, 80))
		var lines := VBoxContainer.new()
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.add_theme_constant_override("separation", 8)
		row.add_child(lines)
		var title := Label.new()
		title.text = String(definition.name_key)
		title.add_theme_font_override("font", _bold(title))
		title.add_theme_font_size_override("font_size", 36)
		lines.add_child(title)
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 10)
		chips.add_theme_constant_override("v_separation", 10)
		lines.add_child(chips)
		for duration: int in definition.supported_durations:
			var duration_label: String = tr(RoundDuration.label_key(duration))
			if definition.category_required:
				for category: StringName in GameModeRegistry.categories(registry):
					var best: int = SaveService.store.best_for_mode(mode, duration, category)
					if best > 0:
						ProgressionWidgets.pill(chips, tr("PROG_CATEGORY_RECORD") % [
							tr(ModePresentation.category_key(category)), duration_label, best,
						], DesignTokens.REWARD)
			else:
				var best: int = SaveService.store.best_for_mode(mode, duration)
				ProgressionWidgets.pill(chips, "%s · %d" % [duration_label, best],
					DesignTokens.REWARD if best > 0 else DesignTokens.TEXT_SECONDARY)
		if chips.get_child_count() == 0:
			ProgressionWidgets.pill(chips, "—", DesignTokens.TEXT_SECONDARY)


func _rewards() -> void:
	var ledger: Dictionary = ProgressionService.progression.data["reward_ledger"]
	_tab_row([&"milestones", &"streak", &"claimed"], _reward_tab, func(tab: StringName) -> void: _reward_tab = tab)
	match _reward_tab:
		&"milestones":
			_milestone_timeline(ledger, "level", ProgressionCatalog.RULES.level_entitlements, "PROG_LEVEL")
		&"streak":
			_milestone_timeline(ledger, "streak", ProgressionCatalog.RULES.streak_entitlements, "PROG_STREAK_DAYS")
		_:
			_claimed_rewards(ledger)


func _milestone_timeline(ledger: Dictionary, source: String, entitlements: Dictionary, label_key: String) -> void:
	var steps: Array = entitlements.keys()
	steps.sort()
	var states: Array[int] = [] # 0 locked, 1 ready to claim, 2 claimed
	for step: int in steps:
		var transaction: Dictionary = ledger.get("%s:%d:reward" % [source, step], {})
		states.append(0 if transaction.is_empty() else (2 if int(transaction.get("claimed_at", 0)) > 0 else 1))
	for index: int in steps.size():
		var step: int = steps[index]
		var entitlement: String = entitlements[step]
		var state: int = states[index]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		_body.add_child(row)
		var rail := Control.new()
		rail.custom_minimum_size.x = 76
		rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var reached := Color("#2FCB87")
		var ahead := Color("#6B4BD8")
		var last: int = steps.size() - 1
		rail.draw.connect(func() -> void:
			var x: float = rail.size.x * 0.5
			var middle: float = rail.size.y * 0.5
			if index > 0:
				rail.draw_line(Vector2(x, -14), Vector2(x, middle), reached if state > 0 else ahead, 6.0, true)
			if index < last:
				rail.draw_line(Vector2(x, middle), Vector2(x, rail.size.y + 14),
					reached if states[index + 1] > 0 else ahead, 6.0, true))
		row.add_child(rail)
		var node: TextureRect = _mission_art("res://assets/rewards/%s.svg" % ("lock" if state == 0 else "done"), 64)
		node.size = Vector2(64, 64)
		rail.add_child(node)
		node.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fills: Array[Color] = [Color("#1E2236"), Color("#2A2848"), Color("#163A30")]
		var borders: Array[Color] = [Color("#3A4160"), DesignTokens.REWARD, DesignTokens.PRIMARY]
		var panel := _mission_panel(fills[state], borders[state], 24)
		panel.content_margin_top = 18
		panel.content_margin_bottom = 18
		panel.shadow_color = Color(borders[state], 0.0 if state == 0 else 0.22)
		panel.shadow_size = 14
		card.add_theme_stylebox_override("panel", panel)
		row.add_child(card)
		var content_row := HBoxContainer.new()
		content_row.add_theme_constant_override("separation", 16)
		card.add_child(content_row)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		content_row.add_child(column)
		var title: Label = ProgressionWidgets.text(column, tr(label_key) % step, DesignTokens.BODY + 6)
		title.add_theme_font_override("font", _bold(title))
		ProgressionWidgets.text(column, "PROG_REWARD_" + entitlement.to_upper(), DesignTokens.CAPTION + 4,
			DesignTokens.TEXT_PRIMARY if state > 0 else DesignTokens.TEXT_SECONDARY)
		if state == 1:
			var claim: Button = ProgressionWidgets.action(column, "PROG_CLAIM",
				_claim.bind("%s:%d:reward" % [source, step]), true)
			claim.custom_minimum_size.y = 88
		content_row.add_child(_reward_art(entitlement, state == 0))


func _reward_art(entitlement: String, locked: bool) -> Control:
	var is_title: bool = entitlement.begins_with("title_")
	var art: TextureRect = _mission_art("res://assets/rewards/%s.svg" % entitlement, 120)
	if is_title:
		art.custom_minimum_size = Vector2(200, 68)
		var word := Label.new()
		word.text = "PROG_PILL_" + entitlement.to_upper()
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		word.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 4)
		word.add_theme_font_override("font", _bold(art))
		word.add_theme_color_override("font_color", DesignTokens.REWARD if entitlement == "title_speedster" else Color("#D9CCFF"))
		art.add_child(word)
		word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if locked:
		art.modulate = Color(1, 1, 1, 0.7)
	return art


func _claimed_rewards(ledger: Dictionary) -> void:
	var available: Array[String] = []
	var claimed: Array[String] = []
	for id: String in ledger:
		var transaction: Dictionary = ledger[id]
		if int(transaction.get("claimed_at", 0)) <= 0:
			available.append(id)
		elif transaction.get("source_type", "") in ["level", "streak", "mission", "weekly", "achievement", "daily"]:
			claimed.append(id)
	available.sort()
	claimed.sort_custom(func(a: String, b: String) -> bool:
		return int(ledger[a]["claimed_at"]) > int(ledger[b]["claimed_at"]))
	if not available.is_empty():
		ProgressionWidgets.text(_body, "PROG_AVAILABLE", DesignTokens.HEADING)
		ProgressionWidgets.action(_body, tr("PROG_CLAIM_ALL_COUNT") % available.size(), _claim_all, true) \
			.custom_minimum_size.y = 120
		for id: String in available:
			_reward(ledger, id)
	ProgressionWidgets.text(_body, "PROG_RECENT_CLAIMS", DesignTokens.HEADING)
	if claimed.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	for id: String in claimed:
		_reward(ledger, id)


func _reward(ledger: Dictionary, id: String) -> void:
	var transaction: Dictionary = ledger[id]
	var entitlement: String = transaction.get("entitlement_id", "")
	var claimed: bool = int(transaction.get("claimed_at", 0)) > 0
	var card := PanelContainer.new()
	var panel := _mission_panel(Color("#163A30") if claimed else Color("#2A2848"),
		DesignTokens.PRIMARY if claimed else DesignTokens.REWARD, 24)
	panel.content_margin_top = 16
	panel.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", panel)
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	card.add_child(row)
	var art: Control
	var text: String
	if entitlement.is_empty():
		art = _mission_art("res://assets/missions/xp.svg", 72)
		text = tr("PROG_REWARD_XP") % int(transaction.get("amount", 0))
	elif _is_chest(id):
		art = _mission_art("res://assets/missions/chest.svg", 96)
		text = tr("PROG_CHEST_CONTENTS") % tr("PROG_REWARD_" + entitlement.to_upper())
	else:
		art = _reward_art(entitlement, false) if ResourceLoader.exists("res://assets/rewards/%s.svg" % entitlement) \
			else _mission_art("res://assets/icons/trophy.svg", 72)
		text = tr("PROG_REWARD_" + entitlement.to_upper())
	if art.custom_minimum_size.x > 120:
		art.custom_minimum_size = Vector2(150, 52)
	else:
		art.custom_minimum_size = Vector2(88, 88)
	row.add_child(art)
	var name_label: Label = ProgressionWidgets.text(row, text, DesignTokens.BODY)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if claimed:
		row.add_child(_mission_art("res://assets/rewards/done.svg", 56))
	else:
		var claim: Button = ProgressionWidgets.action(row, "PROG_CLAIM", _claim.bind(id), true)
		claim.custom_minimum_size = Vector2(240, 96)
		claim.size_flags_horizontal = Control.SIZE_SHRINK_END
		claim.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _add_claim(row: VBoxContainer, id: String) -> void:
	var transaction: Dictionary = ProgressionService.progression.data["reward_ledger"].get(id, {})
	if transaction.is_empty():
		ProgressionWidgets.text(row, "PROG_COMPLETED", DesignTokens.CAPTION)
	elif int(transaction.get("claimed_at", 0)) > 0:
		ProgressionWidgets.text(row, "PROG_CLAIMED", DesignTokens.CAPTION)
	else:
		ProgressionWidgets.action(row, "PROG_CLAIM", _claim.bind(id), true)


func _is_chest(id: String) -> bool:
	return id in ["level:25:reward", "level:50:reward", "level:100:reward", "streak:100:reward"]


func _claim(id: String) -> void:
	_claiming_chest = _is_chest(id)
	if not ProgressionService.claim(id):
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)
	_claiming_chest = false


func _claim_all() -> void:
	var ledger: Dictionary = ProgressionService.progression.data["reward_ledger"]
	for id: String in ledger:
		if _is_chest(id) and int(ledger[id]["claimed_at"]) == 0:
			_claiming_chest = true
			break
	if not ProgressionService.claim_all():
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)
	_claiming_chest = false


func _present(kind: StringName, amount: int) -> void:
	var priority: int = 1
	match kind:
		&"ACHIEVEMENT_UNLOCKED", &"MISSION_COMPLETE": priority = 2
		&"PLAYER_LEVEL_UP", &"REWARD_CLAIMED", &"STREAK_MILESTONE": priority = 3
	_show_notice(tr("PROG_EVENT_" + String(kind)) % amount, priority)
	if kind == &"REWARD_CLAIMED" and _claiming_chest:
		_toast_chest.show()
		_toast_chest.reveal(_reduce_motion())


func _show_notice(message: String, priority: int) -> void:
	if priority < _toast_priority:
		return
	_toast_priority = priority
	_toast.text = message
	_toast.show()
	_toast_timeout.start(2.4)
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	if not _reduce_motion():
		_toast.modulate.a = 0.25
		_toast_tween = create_tween()
		_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.24)


func _clear_toast() -> void:
	_toast_priority = 0
	_toast.hide()
	_toast_chest.hide()


func _reduce_motion() -> bool:
	return SettingsService.reduced_motion or SaveService.store.effect_intensity == SaveStore.EffectIntensity.MINIMAL

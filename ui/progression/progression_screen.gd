extends SafeScreen

const ACHIEVEMENT_CATEGORIES: Array[String] = ["first_steps", "reflex_mastery", "correct_streaks",
	"classic_mastery", "mode_exploration", "duration_mastery", "daily_challenges",
	"weekly_challenges", "player_progression", "playing_consistency"]
const RARITIES: Array[String] = ["common", "rare", "epic", "legendary"]
const AVATARS: Array[String] = ["avatar_default", "avatar_neon", "avatar_sunrise"]
const PAGE_SIZE: int = 10
const T = preload("res://ui/design_system/arena_premium_theme.gd")
## Category filter chips show the badge of that category's first-tier achievement.
const CATEGORY_BADGES: Dictionary[String, String] = {
	"first_steps": "ach_002", "reflex_mastery": "ach_006", "correct_streaks": "ach_011",
	"classic_mastery": "ach_017", "mode_exploration": "ach_025", "duration_mastery": "ach_028",
	"daily_challenges": "ach_031", "weekly_challenges": "ach_036", "player_progression": "ach_043",
	"playing_consistency": "ach_047",
}

var page: StringName = &"dashboard"
## OS-33: Profile reached from Player Progression shows Back; from the bottom navigation it is a root page.
var secondary: bool = false
var _body: VBoxContainer
var _scroll: ScrollContainer
var _duration_ms: int
var _daily_action: Button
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
## OS-36: the Daily Challenge duration picked here is kept for the app session (no save-format change).
static var _daily_duration_ms: int = 0
var _daily_info: GradientCard
var _starting: bool = false
var _hero_shown: bool = false
var _fit_items: Array = []


func _ready() -> void:
	super()
	if page in [&"daily", &"weekly"]:
		OnlineService.track_analytics("challenge", {"mode":String(page),"stage":"viewed"})
	_duration_ms = _daily_duration_ms if _daily_duration_ms > 0 else SaveService.store.round_duration_ms
	if _premium_page():
		_backdrop = PremiumBackdrop.new(&"progression")
		add_child(_backdrop)
		move_child(_backdrop, _background.get_index() + 1)
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		refresh_cosmetic_background()
		content.add_theme_constant_override("separation", ArenaPremiumTheme.px(4))
		if page == &"profile":
			ProfileView.header(content, handle_back, secondary)
		elif _challenge_page():
			ProgressionDashboardView.header(content, handle_back,
				"OS36_DAILY_TITLE" if page == &"daily" else "OS36_WEEKLY_TITLE", "PROG_DASHBOARD")
		elif page == &"achievements":
			ProgressionDashboardView.header(content, handle_back, "PROG_ACHIEVEMENTS", "PROG_DASHBOARD")
		else:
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
	if _premium_page():
		# Inner room so the cards' neon glow is not cut by the scroll clip.
		_glow_pad = MarginContainer.new()
		_glow_pad.name = "GlowRoom"
		_glow_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glow_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_glow_pad)
		_scroll.resized.connect(_fit_dashboard_width)
		_scroll.resized.connect(_fit_dashboard_height)
		_scroll.resized.connect(_fit_profile_height)
		_scroll.resized.connect(_fit_challenge_height)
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
	var dialog := get_node_or_null("AchievementDialog") as SettingsDialog
	if dialog != null and not dialog.is_queued_for_deletion():
		dialog.close()
	elif not _achievement_detail.is_empty():
		_achievement_detail.clear()
		_refresh()
	elif page == &"dashboard" or (page == &"profile" and not secondary):
		SceneRouter.menu()
	elif page == &"edit_profile":
		SceneRouter.progression(&"profile")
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
		ArenaPremiumTheme.px(7.5) if page == &"dashboard" else ArenaPremiumTheme.px(10) if page in [&"profile", &"achievements"] or _challenge_page()
		else 24)
	(_glow_pad if is_instance_valid(_glow_pad) else _scroll as Node).add_child(_body)
	match page:
		&"dashboard": _dashboard()
		&"daily": _daily()
		&"weekly": _weekly()
		&"missions": _missions()
		&"achievements": _achievements()
		&"profile": _profile()
		&"edit_profile": _edit_profile()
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


func _premium_page() -> bool:
	return page in [&"dashboard", &"profile", &"daily", &"weekly", &"achievements"]


func _challenge_page() -> bool:
	return page in [&"daily", &"weekly"]


## Tall phones grow the hero, CTA and cards toward the reference; short phones scroll.
func _fit_challenge_height() -> void:
	if not _challenge_page() or not is_instance_valid(_body) or _fit_items.is_empty():
		return
	ArenaPremiumTheme.fit_tall(_body, _scroll.size.y - ArenaPremiumTheme.px(10), Vector2(8, 16), _fit_items)


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	if not _premium_page():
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
	if display_name.is_empty():
		# Signed-in accounts are named by the server; only a true offline profile is a "local player".
		display_name = OnlineService.account_name()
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
	var parts: Dictionary = ChallengeView.daily(_body, _duration_ms, _set_duration, _start_daily, not _hero_shown)
	_hero_shown = true
	_daily_info = parts["info"]
	_daily_action = parts["play"]
	_daily_action.disabled = _starting
	_fit_items = [[[parts["hero"]], 120, 150], [[_daily_action], 62, 68]]
	_update_daily()
	_fit_challenge_height.call_deferred()
	# Pills and wrapped titles settle one frame later; measure again so nothing slides under the navigation.
	if is_inside_tree():
		if not get_tree().process_frame.is_connected(_fit_challenge_height):
			get_tree().process_frame.connect(_fit_challenge_height, CONNECT_ONE_SHOT)
		get_tree().create_timer(0.2).timeout.connect(_fit_challenge_height)


func _today() -> DailyChallenge:
	var now: int = ProgressionService.clock.now()
	return DailyChallenge.new(ProgressionClock.day(now), _duration_ms, not SettingsService.one_handed)


func _set_duration(value: int) -> void:
	_duration_ms = value
	_daily_duration_ms = value
	_update_daily()


func _update_daily() -> void:
	var challenge: DailyChallenge = _today()
	var data: Dictionary = ProgressionService.progression.data
	var score: int = int(data["daily_challenges"].get(challenge.id, -1))
	ChallengeView.fill_daily_info(_daily_info, {"date": challenge.date,
		"completed": data["reward_ledger"].has("daily:%s:completion" % challenge.date),
		"rolled_back": ProgressionClock.day_index(ProgressionService.clock.now()) < int(data["clock_state"]["day_index"]),
		"best": score, "reward_xp": ProgressionCatalog.RULES.daily_completion_xp,
		"reset": ProgressionClock.day(ProgressionClock.next_day(ProgressionService.clock.now()))})
	# A recorded score replays the same pinned challenge; the reward ledger still pays the first completion only.
	_daily_action.text = "ACTION_RESTART" if score >= 0 else "OS36_PLAY"
	(_daily_action.get_node("Face/Caption") as Label).text = _daily_action.text


func _start_daily() -> void:
	if _starting:
		return
	_starting = true
	_daily_action.disabled = true
	SceneRouter.play(_today().configuration())


func _weekly() -> void:
	var now: int = ProgressionService.clock.now()
	var domain: PlayerProgression = ProgressionService.progression
	var period: Dictionary = domain.data["weekly_challenge"]
	var week_id: String = String(period.get("id", "")).get_slice(":", 1)
	var ledger: Dictionary = domain.data["reward_ledger"]
	var transaction: Dictionary = ledger.get(period.get("id", ""), {})
	var claim: StringName = &"none"
	if period.get("completed", false):
		claim = &"granted" if transaction.is_empty() else (&"claimed" if int(transaction.get("claimed_at", 0)) > 0 else &"ready")
	var claimable: int = ledger.values().filter(func(entry: Variant) -> bool:
		return entry is Dictionary and entry.has("claimed_at") and int(entry["claimed_at"]) == 0).size()
	var parts: Dictionary = ChallengeView.weekly(_body, {"week_id": week_id,
		"reward_xp": ProgressionCatalog.RULES.weekly_completion_xp, "objectives": domain.weekly_objectives(),
		"current_week": week_id == ProgressionClock.week(now), "claim": claim, "claimable": claimable},
		_claim.bind(String(period.get("id", ""))), SceneRouter.progression.bind(&"rewards"), not _hero_shown)
	_hero_shown = true
	_reset_label = parts["reset"]
	# Objective cards are stacked rows, so each grows as its own item.
	_fit_items = [[[parts["hero"]], 118, 165], [[parts["rewards"]], 66, 80]]
	for card: Control in parts["cards"]:
		_fit_items.append([[card], 64, 80])
	_update_reset()
	_fit_challenge_height.call_deferred()
	# Pills and wrapped titles settle one frame later; measure again so nothing slides under the navigation.
	if is_inside_tree():
		if not get_tree().process_frame.is_connected(_fit_challenge_height):
			get_tree().process_frame.connect(_fit_challenge_height, CONNECT_ONE_SHOT)
		get_tree().create_timer(0.2).timeout.connect(_fit_challenge_height)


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
	_reset_label.text = ChallengeView.countdown(reset - now)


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
		var back: NeonButton = GameModesKit.secondary_button("PROG_BACK_LIST", &"back")
		back.name = "BackToList"
		back.pressed.connect(handle_back)
		_body.add_child(back)
		return
	_achievement_hero(unlocked, definitions.size(), percent)
	var categories: Array[String] = ["PROG_ALL_CATEGORIES"]
	for category: String in ACHIEVEMENT_CATEGORIES:
		categories.append("PROG_CATEGORY_" + category.to_upper())
	var rarities: Array[String] = ["PROG_ALL_RARITIES"]
	for rarity: String in RARITIES:
		rarities.append("PROG_RARITY_" + rarity.to_upper())
	_chips("StateFilters", ["PROG_ALL_STATES", "PROG_UNLOCKED", "PROG_LOCKED"], [0, 2, 1][_state],
		func(index: int) -> void: _select_state([0, 2, 1][index]))
	var tones: Array[Color] = [AchievementCard.DONE]
	for rarity: String in RARITIES:
		tones.append(AchievementCard.tone(rarity))
	_chips("RarityFilters", rarities, _rarity, _select_rarity, tones)
	var icons: Array[String] = [""]
	for category: String in ACHIEVEMENT_CATEGORIES:
		icons.append(CATEGORY_BADGES[category])
	_chips("CategoryFilters", categories, _category, _select_category, [], icons)

	var matches: Array[Dictionary] = definitions.filter(_matches)
	if matches.is_empty():
		var empty: Label = ArenaPremiumTheme.label(_body, "PROG_EMPTY_FILTER", 15.0, AchievementCard.TEXT_SECONDARY)
		empty.name = "EmptyFilter"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(empty)
		return
	var last: int = ceili(float(matches.size()) / PAGE_SIZE) - 1
	_achievement_page = clampi(_achievement_page, 0, last)
	var start: int = _achievement_page * PAGE_SIZE
	var list := VBoxContainer.new()
	list.name = "AchievementList"
	list.add_theme_constant_override("separation", ArenaPremiumTheme.px(11))
	_body.add_child(list)
	for index: int in range(start, mini(start + PAGE_SIZE, matches.size())):
		var card := AchievementCard.new()
		list.add_child(card)
		card.configure(matches[index])
		card.inspected.connect(_inspect)
	if last == 0:
		return
	var navigation := HBoxContainer.new()
	navigation.name = "Pager"
	navigation.add_theme_constant_override("separation", ArenaPremiumTheme.px(10))
	_body.add_child(navigation)
	for spec: Array in [["PROG_PREVIOUS", &"back", -1, _achievement_page == 0], ["PROG_NEXT", &"play", 1,
			_achievement_page == last]]:
		var button: NeonButton = GameModesKit.secondary_button(spec[0], spec[1])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = spec[3]
		button.pressed.connect(_change_page.bind(spec[2]))
		navigation.add_child(button)
		if spec[2] < 0:
			var page_label: Label = ArenaPremiumTheme.label(navigation, tr("PROG_PAGE_COUNT") % [_achievement_page + 1,
				last + 1], 14.0, AchievementCard.TEXT_SECONDARY, 0.6)
			page_label.name = "PageCount"
			page_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			page_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			navigation.add_child(page_label)


## Glowing trophy with laurel wings, then the gold progress card (real unlocked count and percentage).
func _achievement_hero(unlocked: int, total: int, percent: int) -> void:
	var stage := TextureRect.new()
	stage.name = "TrophyStage"
	stage.texture = load("res://assets/statistics/stats_trophy_hero.svg") as Texture2D
	stage.custom_minimum_size.y = T.px(118)
	stage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(stage)
	var gold: Color = AchievementCard.XP_GOLD
	var params: Dictionary = T.gm_card(gold, Color("#E9A52A"), 0.35, 18.0)
	params["fill_a"] = Color("#211D2A")
	params["fill_b"] = Color("#141A2E")
	params["spot_a"] = Color(gold, 0.14)
	var card := GradientCard.new(params, Vector4(14, 12, 12, 12))
	card.name = "AchievementSummary"
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	var cup: TextureRect = T.icon("", 40)
	cup.texture = GameResultLayout.art("st_trophy")
	row.add_child(cup)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", T.px(4))
	row.add_child(lines)
	var count: Label = T.label(card, tr("PROG_COUNTER") % [unlocked, total], 28.0, gold.lightened(0.25), 1.0)
	count.name = "UnlockedCount"
	count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ArcadeTypography.use_tabular(count)
	lines.add_child(count)
	var caption: Label = T.label(card, tr("PROG_ACHIEVEMENT_COUNT") % [unlocked, total, percent], 14.0,
		AchievementCard.TEXT_SECONDARY)
	caption.name = "CompletionCaption"
	caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(caption)
	lines.add_child(AchievementCard.meter(unlocked, total, gold, 8.0))
	var hexagon: TextureRect = T.icon("", 62)
	hexagon.name = "SummaryBadge"
	hexagon.texture = AchievementCard.art("ach_summary_hex")
	row.add_child(hexagon)


## A side-scrolling row of compact filter chips; the selected chip shows a check and is scrolled into view.
## `tones` colour each chip (rarity), `icons` add a category badge before the text.
func _chips(strip_name: String, keys: Array[String], selected: int, pick: Callable, tones: Array[Color] = [],
		icons: Array[String] = []) -> void:
	var strip := ScrollContainer.new()
	strip.name = strip_name
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_body.add_child(strip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(8))
	strip.add_child(row)
	for index: int in keys.size():
		var active: bool = index == selected
		var tint: Color = tones[index] if index < tones.size() else AchievementCard.DONE
		if index == 0:
			tint = AchievementCard.DONE
		var chip := Button.new()
		chip.name = "Chip_%d" % index
		chip.text = keys[index]
		chip.focus_mode = Control.FOCUS_ALL
		chip.custom_minimum_size.y = T.px(36)
		chip.add_theme_font_size_override("font_size", T.px(13.5))
		chip.add_theme_font_override("font", _bold(chip))
		chip.add_theme_constant_override("h_separation", T.px(6))
		chip.add_theme_constant_override("icon_max_width", T.px(16))
		var icon_id: String = icons[index] if index < icons.size() else ""
		if active:
			chip.icon = AchievementCard.art("ach_status_done")
		elif not icon_id.is_empty():
			chip.icon = AchievementCard.art(icon_id)
		var colored: bool = active or index > 0 and not tones.is_empty()
		var ink: Color = tint.lightened(0.2) if colored else AchievementCard.TEXT
		for state: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color",
				"icon_hover_pressed_color"]:
			chip.add_theme_color_override(state, AchievementCard.DONE if active else ink if colored else Color("#C9B6FF"))
		var face := StyleBoxFlat.new()
		face.bg_color = Color(tint, 0.18) if active else Color(tint, 0.06) if colored else Color("#151B30")
		face.border_color = tint if active else Color(tint, 0.55) if colored else Color("#2E3756")
		face.set_border_width_all(maxi(2, T.px(1)))
		face.set_corner_radius_all(T.px(18))
		face.content_margin_left = T.px(12)
		face.content_margin_right = T.px(14)
		if active:
			face.shadow_color = Color(tint, 0.3)
			face.shadow_size = T.px(4)
		var focus := face.duplicate() as StyleBoxFlat
		focus.border_color = T.CYAN
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			chip.add_theme_stylebox_override(state, face)
		chip.add_theme_stylebox_override(&"focus", focus)
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			chip.add_theme_color_override("font%s_color" % state, AchievementCard.TEXT if active else ink)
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
	# OS-33: hero, quick navigation, Quick Stats, achievement showcase, Edit Profile, account card.
	# Detailed statistics, records and editing stay on their own screens.
	var domain: PlayerProgression = ProgressionService.progression
	var profile: Dictionary = domain.data["profile"]
	var open_edit: Callable = SceneRouter.progression.bind(&"edit_profile")
	_xp_meter = ProfileView.hero(_body, profile, domain.level_progress(), open_edit)
	_xp_level = domain.level()
	ProfileView.quick_actions(_body)
	var stats: GridContainer = ProfileView.quick_stats(_body, profile)
	ProfileView.achievements(_body, ProfileView.showcase(domain.achievements()), _inspect_badge)
	ProfileView.edit_button(_body, open_edit)
	ProfileView.account_card(_body)
	_fit_stat_columns.call_deferred(stats)
	_fit_profile_height.call_deferred()


## Tall phones grow the hero, cards, tiles and gaps toward their spec maxima instead of leaving an empty
## band above the navigation; short phones keep base sizes and scroll.
func _fit_profile_height() -> void:
	if page != &"profile" or not is_instance_valid(_body):
		return
	var cards: Array = []
	var tiles: Array = []
	var badges: Array = []
	for name: String in ["QuickActions", "StatTiles", "Badges"]:
		var holder: Node = _body.find_child(name, true, false)
		if holder != null:
			({"QuickActions": cards, "StatTiles": tiles, "Badges": badges}[name] as Array).append_array(holder.get_children())
	ArenaPremiumTheme.fit_tall(_body, _scroll.size.y - ArenaPremiumTheme.px(10), Vector2(10, 14), [
		[[_body.find_child("ProfileHero", false, false)], 112, 138], [cards, 84, 104], [tiles, 54, 66],
		[badges, 50, 62], [[_body.find_child("EditProfile", false, false)], 46, 52]])


## Four tiles in a row unless a tile would get narrower than 76 pt (small phones, large text): then 2x2.
func _fit_stat_columns(grid: GridContainer) -> void:
	if not is_instance_valid(grid):
		return
	var columns: int = 4 if grid.size.x >= ArenaPremiumTheme.px(76) * 4 + ArenaPremiumTheme.px(7) * 3 else 2
	if grid.columns != columns:
		grid.columns = columns


## Badge tap: read-only details (name, description, requirement, progress, reward). Never claims anything.
func _inspect_badge(definition: Dictionary) -> void:
	var dialog := SettingsDialog.new(String(definition["title_key"]))
	dialog.name = "AchievementDialog"
	add_child(dialog)
	var card := AchievementCard.new()
	card.name = "AchievementDetail"
	dialog.body.add_child(card)
	card.configure(definition, true)
	dialog.button("OS33_CLOSE", false, dialog.close)


## Display name and avatar choice, moved off the main profile (OS-31 §16).
func _edit_profile() -> void:
	var data: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = data["profile"]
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

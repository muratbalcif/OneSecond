extends SafeScreen

## Seasons (OS-24 data, OS-34 premium layout). Pages: main, rewards, history, leaderboard.
## Presentation states come from CompetitionPremium.season_state; countdowns run locally from the server's
## own timestamps and the screen refreshes once when one reaches zero. Nothing is activated or granted here.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const CP = preload("res://ui/competition/competition_premium.gd")
const MAX_CONTENT_WIDTH: float = 1180.0
const GLOW_ROOM: float = 5.0

static var _seen_seasons: Dictionary = {}

## API seam: defaults to OnlineService.call_api; tests and captures pass a fake with the same signature.
var api: Callable
var page: StringName = &"main"
var state: CP.SeasonState = CP.SeasonState.LOADING
var _body: VBoxContainer
var _scroll: ScrollContainer
var _generation: int
var _season: Dictionary = {}
var _upcoming: Dictionary = {}
var _current: Dictionary = {}
var _me: Dictionary = {}
var _rewards: Array = []
var _leagues: Array = []
var _server_time: String = ""
var _reply_ticks: int = 0
var _countdown: Label
var _countdown_target: String = ""
var _timer: Timer
var _history: Array = []
var _history_cursor: String = ""
var _signed_in: bool = false


func _ready() -> void:
	super()
	OnlineService.track_analytics("season", {"stage":"viewed"})
	if not api.is_valid():
		api = OnlineService.call_api
	var backdrop := PremiumBackdrop.new(&"season")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(6))
	_header()
	_scroll = ScrollContainer.new()
	_scroll.name = "SeasonScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	content.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.name = "GlowRoom"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.name = "SeasonBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(11))
	pad.add_child(_body)
	_scroll.resized.connect(_fit_width.bind(pad))
	_scroll.resized.connect(_fit_reference_fold)
	_timer = Timer.new()
	_timer.name = "Countdown"
	_timer.wait_time = 1.0
	_timer.timeout.connect(_tick)
	add_child(_timer)
	_signed_in = not OnlineService.player.is_empty()
	OnlineService.changed.connect(_on_online_changed)
	_load()


func _fit_width(pad: MarginContainer) -> void:
	var side: int = T.px(GLOW_ROOM) + int(maxf(0.0, _scroll.size.x - MAX_CONTENT_WIDTH) * 0.5)
	pad.add_theme_constant_override("margin_left", side)
	pad.add_theme_constant_override("margin_right", side)
	pad.add_theme_constant_override("margin_top", T.px(GLOW_ROOM))
	pad.add_theme_constant_override("margin_bottom", T.px(GLOW_ROOM))


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	var edge: int = T.px(T.PAD_H - GLOW_ROOM)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", T.px(8) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", T.px(6) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func _on_online_changed() -> void:
	var signed_in: bool = not OnlineService.player.is_empty()
	if signed_in != _signed_in:
		_signed_in = signed_in
		page = &"main"
		_load()


func handle_back() -> void:
	if page != &"main":
		page = &"main"
		_generation += 1
		_render()
		return
	SceneRouter.competition()


func _clear() -> void:
	_timer.stop()
	_countdown = null
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()


func _header() -> void:
	var row: HBoxContainer = CP.header(content, "OS24_SEASONS_TITLE", handle_back)
	var title: Label = row.get_node("Title")
	row.remove_child(title)
	var emblem := HBoxContainer.new()
	emblem.size_flags_horizontal = SIZE_EXPAND_FILL
	emblem.alignment = BoxContainer.ALIGNMENT_CENTER
	emblem.add_theme_constant_override("separation", T.px(7))
	row.add_child(emblem)
	row.move_child(emblem, 1)
	emblem.add_child(T.icon("laurel", 24))
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	emblem.add_child(title)
	var mirror := T.icon("laurel", 24)
	mirror.flip_h = true
	emblem.add_child(mirror)


func _hero() -> void:
	var subtitle := CP.line(_body, _body, "OS34_SEASON_REFERENCE_SUBTITLE", 12.5, Color("#CFCCE8"))
	subtitle.name = "SeasonsHero"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _load() -> void:
	_generation += 1
	_clear()
	_season = {}
	_upcoming = {}
	_me = {}
	_hero()
	var feature: bool = OnlineService.enabled("FEATURE_SEASONS")
	var signed_in: bool = not OnlineService.player.is_empty()
	if not feature or not signed_in:
		state = CP.season_state(feature, signed_in, "", {}, {})
		_render()
		return
	state = CP.SeasonState.LOADING
	CP.skeleton(_body, [196, 94, 52])
	var generation: int = _generation
	var current: OnlineHttp.Reply = await api.call("/seasons/current")
	if generation != _generation:
		return
	_reply_ticks = Time.get_ticks_msec()
	if not current.ok() or not current.data is Dictionary:
		state = CP.season_state(true, true, current.code if not current.code.is_empty() else "ERROR", {}, {})
		_render()
		return
	_current = current.data
	_server_time = str(_current.get("server_time", ""))
	_season = _current.get("season", {}) if _current.get("season") is Dictionary else {}
	_rewards = _current.get("rewards", []) if _current.get("rewards") is Array else []
	_leagues = _current.get("leagues", []) if _current.get("leagues") is Array else []
	if _season.is_empty():
		# /seasons/current only covers ACTIVE/FINALIZING; the public list tells us about a scheduled one.
		var listing: OnlineHttp.Reply = await api.call("/seasons")
		if generation != _generation:
			return
		if listing.ok() and listing.data is Dictionary and listing.data.get("seasons") is Array:
			_upcoming = CP.upcoming_season(listing.data["seasons"], str(listing.data.get("server_time", _server_time)))
	else:
		var me: OnlineHttp.Reply = await api.call("/seasons/%s/me" % str(_season.get("id", "")).uri_encode())
		if generation != _generation:
			return
		if me.ok() and me.data is Dictionary:
			_me = me.data
	state = CP.season_state(true, true, "", _season, _upcoming)
	_render()


func _render() -> void:
	_clear()
	match page:
		&"rewards":
			_rewards_page()
		&"history":
			_history_page()
		&"leaderboard":
			_leaderboard_page()
		_:
			_main_page()


func _main_page() -> void:
	_hero()
	match state:
		CP.SeasonState.FEATURE_DISABLED:
			_body.add_child(CP.notice("Unavailable", "calendar_empty", "OS34_UNAVAILABLE_TITLE", "OS34_UNAVAILABLE_BODY", []))
			return
		CP.SeasonState.SIGN_IN_REQUIRED:
			_sign_in_notice()
			return
		CP.SeasonState.OFFLINE:
			_body.add_child(CP.notice("Offline", "calendar_empty", "OS34_OFFLINE_TITLE", "OS34_OFFLINE_BODY",
				[["Retry", "OS34_RETRY", _load, true]]))
			return
		CP.SeasonState.ERROR:
			_body.add_child(CP.notice("Error", "calendar_empty", "OS34_ERROR_TITLE", "OS19_REQUEST_FAILED",
				[["Retry", "OS34_RETRY", _load, true]]))
			return
		CP.SeasonState.LOADING:
			CP.skeleton(_body, [196, 94, 52])
			return
		CP.SeasonState.NO_ACTIVE_SEASON:
			_body.add_child(CP.state_card("NoActiveSeason", "calendar_empty", "OS34_NO_ACTIVE_SEASON", "OS34_NO_ACTIVE_BODY"))
		CP.SeasonState.UPCOMING_SEASON:
			_body.add_child(_upcoming_card())
		_:
			_maybe_announcements()
			_body.add_child(_active_card())
			_show_reward_panel(true)
			var space := Control.new()
			space.name = "RewardFooterSpace"
			space.mouse_filter = MOUSE_FILTER_IGNORE
			_body.add_child(space)
			if not get_tree().process_frame.is_connected(_fit_reference_fold):
				get_tree().process_frame.connect(_fit_reference_fold, CONNECT_ONE_SHOT)
	CP.row_of(_body, "SeasonLinks", [
		CP.nav_card("RankedPlay", "rk_trophy_gold", "OS34_RANKED_PLAY", "OS34_CLIMB_RANKS", SceneRouter.ranked_dashboard),
		CP.nav_card("SeasonRewards", "reward_star", "OS34_SEASON_REWARDS", "OS34_EXCLUSIVE_ITEMS", _set_page.bind(&"rewards")),
		CP.nav_card("SeasonHistory", "history_chart", "OS34_SEASON_HISTORY", "OS34_PAST_SEASONS", _set_page.bind(&"history")),
	])
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		_body.add_child(CP.primary_action("PlayRanked", "OS34_PLAY_RANKED", SceneRouter.ranked_dashboard))
	if state in [CP.SeasonState.ACTIVE_SEASON, CP.SeasonState.FINALIZING]:
		_body.add_child(CP.secondary_action("SeasonLeaderboard", "trophy_purple", "OS34_SEASON_LEADERBOARD",
			_set_page.bind(&"leaderboard")))
	if state in [CP.SeasonState.ACTIVE_SEASON, CP.SeasonState.FINALIZING]:
		_season_progress()


func _fit_reference_fold() -> void:
	if not is_instance_valid(_body):
		return
	var gap := _body.get_node_or_null("RewardFooterSpace") as Control
	var rewards := _body.get_node_or_null("SeasonRewardsPanel") as Control
	if gap == null or rewards == null:
		return
	var end_in_scroll: float = rewards.global_position.y + rewards.size.y - _scroll.global_position.y + _scroll.scroll_vertical
	gap.custom_minimum_size.y = maxf(0, _scroll.size.y - end_in_scroll + T.px(8))


func _sign_in_notice() -> void:
	var actions: Array = [["SignIn", "OS34_SIGN_IN", _sign_in, true]]
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		actions.append(["CreateAccount", "OS34_CREATE_ACCOUNT", SceneRouter.auth.bind(&"register"), false])
	_body.add_child(CP.notice("SignInNotice", "laurel_trophy", "OS34_SIGN_IN_TITLE", "OS34_SIGN_IN_BODY", actions))


func _set_page(target: StringName) -> void:
	page = target
	_render()
	_scroll.scroll_vertical = 0


## Scheduled season: number, name, start date and a live countdown from server timestamps.
func _upcoming_card() -> GradientCard:
	var card := CP.state_card("UpcomingSeason", "calendar_hero", str(_upcoming.get("title_key", "OS34_UPCOMING_SEASON")),
		str(_upcoming.get("description_key", "")))
	var column := card.content.get_node("Column") as VBoxContainer
	var number := T.label(card, "", 12.5, T.CYAN, 1.0)
	number.name = "SeasonNumber"
	number.text = tr("OS34_SEASON_NUMBER") % int(_upcoming.get("season_number", 0))
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(number)
	column.move_child(number, 1)
	var label := T.label(card, "OS34_STARTS_IN", 12.0, T.TEXT_SECONDARY)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	_countdown = T.label(card, "", 22.0, T.MINT, 1.0)
	_countdown.name = "CountdownValue"
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_countdown)
	var starts: String = str(_upcoming.get("starts_at", ""))
	CP.line(column, card, starts.substr(0, 10), 11.5, T.TEXT_MUTED, 0.0, false).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start_countdown(starts)
	return card


## The API supplies the season number, countdown end and verified-match qualification.
func _active_card() -> GradientCard:
	var finalizing: bool = state == CP.SeasonState.FINALIZING
	var surface: Dictionary = T.hero_purple()
	surface.merge({"radius": 17.0, "fill_a": Color("#2D104A"), "fill_b": Color("#15112B"),
		"border_a": Color("#FA62FF"), "border_b": Color("#A33BF5"),
		"glow_color": Color("#D348FFB0"), "glow_size": 13.0}, true)
	var card := GradientCard.new(surface, Vector4(11, 9, 13, 10))
	card.name = "ActiveSeason"
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(7))
	card.content.add_child(row)
	var trophy := T.icon("season_trophy", 99)
	trophy.name = "SeasonTrophy"
	row.add_child(trophy)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", T.px(4))
	row.add_child(column)
	var headline := HBoxContainer.new()
	headline.add_theme_constant_override("separation", T.px(5))
	column.add_child(headline)
	var title := T.label(card, tr("OS34_SEASON_REFERENCE_NUMBER") % int(_season.get("season_number", 0)), 22, T.TEXT, 1.0)
	title.name = "SeasonName"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	headline.add_child(title)
	var accent: Color = T.WARNING if finalizing else Color("#39F2ED")
	var pill := StatusPill.new(tr("OS34_FINALIZING" if finalizing else "OS34_SEASON_REFERENCE_ACTIVE"),
		Color("#211D42") if finalizing else Color("#132B41"), accent, accent, 10.0)
	pill.size_flags_vertical = SIZE_SHRINK_CENTER
	headline.add_child(pill)
	if finalizing:
		CP.line(column, card, "OS34_FINALIZING_BODY", 11.0)
	else:
		var clock := HBoxContainer.new()
		clock.add_theme_constant_override("separation", T.px(5))
		column.add_child(clock)
		clock.add_child(T.icon("rk_calendar_small", 14))
		_countdown = T.label(card, "", 12.0, Color("#E3DCF8"), 0.6)
		_countdown.name = "CountdownValue"
		clock.add_child(_countdown)
		_start_countdown(str(_season.get("ends_at", "")))
	var rating: Dictionary = _me.get("rating", {}) if _me.get("rating") is Dictionary else {}
	var required: int = int(rating.get("eligibility_matches_required", 0))
	if required > 0:
		var played: int = maxi(0, int(rating.get("verified_matches", 0)))
		var matches := HBoxContainer.new()
		column.add_child(matches)
		var label := CP.line(matches, card, "OS34_SEASON_REFERENCE_MATCHES", 11.0, T.TEXT_SECONDARY)
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		var count := CP.line(matches, card, "%d / %d" % [mini(played, required), required], 11.0, T.TEXT, 1.0, false)
		count.name = "SeasonMatchProgress"
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		var progress := PremiumProgressBar.new(7.0)
		progress.name = "SeasonMatches"
		progress.colors(Color("#C75AF6"), Color("#36DBEF"))
		column.add_child(progress)
		progress.ready.connect(func() -> void:
			progress.configure(mini(played, required), required, false), CONNECT_ONE_SHOT)
	return card


## Player's seasonal league, RP, position and reward eligibility as reported by /seasons/:id/me.
func _season_progress() -> void:
	var rating: Dictionary = _me.get("rating", {}) if _me.get("rating") is Dictionary else {}
	if rating.is_empty():
		return
	var league: String = str(rating.get("current_league", "bronze"))
	_body.add_child(CP.league_card(league, CP.league_progress(rating, "current_rating"), Callable(), "OS34_LEAGUE_PROGRESS"))
	var tiles: Array = []
	var required: int = int(rating.get("eligibility_matches_required", 0))
	var played: int = int(rating.get("verified_matches", 0))
	if required > 0:
		tiles.append(CP.stat_card("Eligibility", "controller_mint", "%d / %d" % [mini(played, required), required],
			"OS34_REWARD_ELIGIBILITY", T.CYAN))
	var ranks: Dictionary = _me.get("ranks", {}) if _me.get("ranks") is Dictionary else {}
	if ranks.get("global") != null:
		tiles.append(CP.stat_card("Position", "trophy_purple", "#%d" % int(ranks["global"]), "OS24_RANK_GLOBAL", T.PURPLE_LIGHT))
	if not tiles.is_empty():
		CP.row_of(_body, "SeasonStats", tiles)


func _start_countdown(target_iso: String) -> void:
	_countdown_target = target_iso
	_tick()
	if CP.remaining_ms(target_iso, _server_time, Time.get_ticks_msec() - _reply_ticks) > 0:
		_timer.start()


## Local countdown from the server clock; at zero the authoritative state is fetched once more.
func _tick() -> void:
	if not is_instance_valid(_countdown):
		_timer.stop()
		return
	var left: int = CP.remaining_ms(_countdown_target, _server_time, Time.get_ticks_msec() - _reply_ticks)
	_countdown.text = CP.format_countdown(left)
	if state == CP.SeasonState.ACTIVE_SEASON and left >= 0:
		if left >= 86400000:
			@warning_ignore("integer_division")
			_countdown.text = tr("OS34_SEASON_REFERENCE_LEFT_DH") % [left / 86400000, (left / 3600000) % 24]
		else:
			_countdown.text = tr("OS34_SEASON_REFERENCE_LEFT") % _countdown.text
	if left == 0 and not _timer.is_stopped():
		_timer.stop()
		_load.call_deferred()


func _rewards_page() -> void:
	_show_reward_panel(false)


func _show_reward_panel(compact: bool) -> void:
	var panel_style: Dictionary = T.settings_section()
	panel_style.merge({"radius": 17.0, "fill_a": Color("#1A123C"), "fill_b": Color("#0F152B"),
		"border_a": Color("#6848A9"), "border_b": Color("#313B68"), "glow_size": 0.0}, true)
	var panel := GradientCard.new(panel_style, Vector4(11, 9, 11, 11))
	panel.name = "SeasonRewardsPanel"
	_body.add_child(panel)
	if compact:
		panel.resized.connect(_fit_reference_fold, CONNECT_DEFERRED)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", T.px(5))
	panel.content.add_child(list)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", T.px(9))
	list.add_child(head)
	head.add_child(T.icon("home_gift", 27))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.add_theme_constant_override("separation", 0)
	head.add_child(copy)
	CP.line(copy, panel, "OS34_SEASON_REWARDS", 16.0, T.TEXT, 1.0)
	CP.line(copy, panel, "OS34_SEASON_REFERENCE_REWARDS", 10.5, Color("#D3CDEB"))
	if _season.is_empty() or _rewards.is_empty():
		list.add_child(CP.inset_empty("rk_reward_chest", "OS34_NO_ACTIVE_SEASON", "OS34_REWARDS_NONE"))
		if not compact:
			_body.add_child(CP.secondary_action("BackToSeasons", "rk_calendar_small", "OS34_BACK_TO_SEASONS", handle_back))
		return
	var rating: Dictionary = _me.get("rating", {}) if _me.get("rating") is Dictionary else {}
	var reward: Dictionary = _me.get("reward", {}) if _me.get("reward") is Dictionary else {}
	var status: String = str(_season.get("status", ""))
	for entry: Variant in _rewards:
		if entry is Dictionary:
			list.add_child(_reward_card(entry, rating, reward, status, compact))
	var footer := PanelContainer.new()
	footer.name = "RewardsFootnote"
	var footer_style := StyleBoxFlat.new()
	footer_style.bg_color = Color("#1D1A40")
	footer_style.border_color = Color("#4D3A77")
	footer_style.set_border_width_all(1)
	footer_style.set_corner_radius_all(T.px(12))
	footer_style.set_content_margin_all(T.px(7))
	footer.add_theme_stylebox_override("panel", footer_style)
	list.add_child(footer)
	var note := HBoxContainer.new()
	note.add_theme_constant_override("separation", T.px(6))
	footer.add_child(note)
	note.add_child(T.icon("rk_info", 16))
	var note_label := CP.line(note, panel, "OS34_REWARDS_AUTO", 10.5, Color("#DAD5F0"))
	note_label.size_flags_horizontal = SIZE_EXPAND_FILL
	if not compact and str(reward.get("status", "")) == "GRANTED":
		_acknowledge()


func _reward_card(entry: Dictionary, rating: Dictionary, reward: Dictionary, season_status: String, compact: bool) -> PanelContainer:
	var league: String = str(entry.get("league", "bronze"))
	var reward_state: CP.RewardState = CP.reward_state(league, rating, reward, season_status)
	var box := PanelContainer.new()
	box.name = "Reward_" + league
	var style := StyleBoxFlat.new()
	var highlighted: bool = not rating.is_empty() and str(rating.get("current_league", "")) == league
	style.bg_color = Color("#271846") if highlighted else Color("#171C32")
	style.border_color = Color("#DC63FF") if highlighted else Color("#3E3C59")
	style.set_border_width_all(T.px(1) if highlighted else 1)
	if highlighted:
		style.shadow_color = Color("#D54AF266")
		style.shadow_size = T.px(6)
	style.set_corner_radius_all(T.px(12))
	style.set_content_margin_all(T.px(5))
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(9))
	box.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.league_id = league
	badge.custom_minimum_size = Vector2.ONE * T.px(34)
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(badge)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	CP.line(column, box, tr("OS34_LEAGUE_NAME") % CP.league_name(league), 14.0, T.TEXT, 0.9, false)
	for ladder: Variant in _leagues:
		if ladder is Dictionary and str(ladder.get("id", "")) == league:
			var low: String = WalletChip.grouped(int(ladder.get("min_rp", 0)))
			var high: Variant = ladder.get("max_rp")
			var display: String = "%s+ RP" % low if high == null else "%s – %s RP" % [low, WalletChip.grouped(int(high))]
			var range_label := CP.line(column, box, display, 10.5, T.CYAN if highlighted else T.TEXT_SECONDARY, 0.0, false)
			range_label.name = "LeagueRange"
			range_label.autowrap_mode = TextServer.AUTOWRAP_OFF
			break
	for cosmetic: Variant in entry.get("cosmetics", []) if entry.get("cosmetics") is Array else []:
		var item: CosmeticDefinition = CosmeticService.catalog.get_item(str(cosmetic)) if CosmeticService.catalog != null else null
		CP.line(column, box, tr(item.title_key) if item != null else tr(reward_kind_key(str(cosmetic))), 9.5, T.TEXT_SECONDARY, 0.0, false)
	var amount: int = int(entry.get("sc", 0))
	if amount > 0:
		row.add_child(T.icon("coin", 19))
		var amount_label := CP.line(row, box, "%s SC" % WalletChip.grouped(amount), 11.5, T.TEXT, 0.6, false)
		amount_label.name = "RewardAmount"
		amount_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		amount_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if compact:
		return box
	var pill := StatusPill.new(tr(CP.reward_state_key(reward_state)), Color("#1C1D36"),
		T.MINT if reward_state == CP.RewardState.GRANTED else (T.CYAN if reward_state == CP.RewardState.ELIGIBLE else Color("#3B3D66")),
		T.TEXT if reward_state != CP.RewardState.LOCKED else T.TEXT_MUTED, 10.5)
	pill.name = "RewardState"
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pill)
	return box


## Completed seasons, 20 per page from the server cursor.
func _history_page() -> void:
	var panel: Array = CP.panel("SeasonHistoryPanel", "history_chart", "OS34_SEASON_HISTORY")
	_body.add_child(panel[0])
	var list: VBoxContainer = panel[1]
	if state in [CP.SeasonState.SIGN_IN_REQUIRED, CP.SeasonState.FEATURE_DISABLED]:
		list.add_child(CP.inset_empty("history_chart", "OS34_SIGN_IN_TITLE", "OS34_SIGN_IN_BODY"))
		return
	CP.skeleton(list, [64, 64])
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/seasons/me/history")
	if generation != _generation or not is_instance_valid(list):
		return
	for child: Node in list.get_children():
		child.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		list.add_child(CP.inset_empty("history_chart", "OS34_ERROR_TITLE", CP.error_key(reply.code)))
		_body.add_child(CP.secondary_action("Retry", "history_chart", "OS34_RETRY", _set_page.bind(&"history")))
		return
	_history = reply.data.get("items", []) if reply.data.get("items") is Array else []
	_history_cursor = str(reply.data.get("next_cursor")) if reply.data.get("next_cursor") is String else ""
	_fill_history(list)


func _fill_history(list: VBoxContainer) -> void:
	if _history.is_empty():
		var empty := CP.state_card("NoPastSeasons", "history_chart", "OS34_NO_PAST_SEASONS", "OS34_NO_PAST_BODY")
		list.add_child(empty)
		_body.add_child(CP.secondary_action("BackToSeasons", "rk_calendar_small", "OS34_BACK_TO_SEASONS", handle_back))
		return
	for item: Variant in _history:
		if item is Dictionary:
			list.add_child(_history_card(item))
	if not _history_cursor.is_empty():
		_body.add_child(CP.secondary_action("LoadMore", "history_chart", "OS34_LOAD_MORE", _more_history.bind(list)))


func _more_history(list: VBoxContainer) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/seasons/me/history?cursor=" + _history_cursor.uri_encode())
	if generation != _generation or not reply.ok() or not reply.data is Dictionary:
		return
	_history.append_array(reply.data.get("items", []) if reply.data.get("items") is Array else [])
	_history_cursor = str(reply.data.get("next_cursor")) if reply.data.get("next_cursor") is String else ""
	_render()


func _history_card(item: Dictionary) -> PanelContainer:
	var season: Dictionary = item.get("season", {}) if item.get("season") is Dictionary else {}
	var league: String = str(item.get("final_league", "bronze"))
	var box := PanelContainer.new()
	box.name = "PastSeason"
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#151935")
	style.border_color = Color(T.league_color(league), 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(T.px(12))
	style.set_content_margin_all(T.px(8))
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(9))
	box.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.league_id = league
	badge.custom_minimum_size = Vector2.ONE * T.px(48)
	row.add_child(badge)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	CP.line(column, box, tr("OS34_SEASON_NUMBER") % int(season.get("season_number", 0)), 11.0, T.CYAN, 0.9, false)
	CP.line(column, box, str(season.get("title_key", "")), 14.5, T.TEXT, 0.9)
	CP.line(column, box, tr("OS34_DATES") % [str(season.get("starts_at", "")).substr(0, 10), str(season.get("ends_at", "")).substr(0, 10)],
		11.0, T.TEXT_MUTED, 0.0, false)
	var parts := PackedStringArray([tr("OS34_FINAL_RESULT") % [CP.league_name(league), int(item.get("final_rating", 0))]])
	if item.get("global_rank") != null:
		parts.append(tr("OS34_POSITION") % int(item.get("global_rank")))
	var reward: Dictionary = item.get("reward", {}) if item.get("reward") is Dictionary else {}
	if int(reward.get("sc_amount", 0)) > 0:
		parts.append(tr("OS34_REWARD_SC") % int(reward.get("sc_amount", 0)))
	CP.line(column, box, " · ".join(parts), 11.5, T.TEXT_SECONDARY, 0.0, false)
	return box


func _leaderboard_page() -> void:
	var panel: Array = CP.panel("SeasonBoard", "trophy_purple", "OS34_SEASON_LEADERBOARD")
	_body.add_child(panel[0])
	var list: VBoxContainer = panel[1]
	CP.skeleton(list, [44, 44, 44])
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/seasons/%s/leaderboard?scope=global" % str(_season.get("id", "")).uri_encode())
	if generation != _generation or not is_instance_valid(list):
		return
	for child: Node in list.get_children():
		child.queue_free()
	var entries: Array = reply.data.get("entries", []) if reply.ok() and reply.data is Dictionary and reply.data.get("entries") is Array else []
	if not reply.ok():
		list.add_child(CP.inset_empty("trophy_purple", "OS34_ERROR_TITLE", CP.error_key(reply.code)))
		return
	if entries.is_empty():
		list.add_child(CP.inset_empty("trophy_purple", "OS24_BOARD_EMPTY", ""))
		return
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", T.px(8))
		list.add_child(row)
		CP.line(row, panel[0], "#%d" % int(entry.get("rank", 0)), 13.0, T.TEXT_SECONDARY, 0.8, false)
		var badge := RankedLeagueBadge.new()
		badge.league_id = str(entry.get("league", "bronze"))
		badge.custom_minimum_size = Vector2.ONE * T.px(30)
		row.add_child(badge)
		var name_label := CP.line(row, panel[0], PlayerIdentity.display_name(entry), 13.5, T.TEXT, 0.8, false)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		CP.line(row, panel[0], tr("OS20_RP_VALUE") % int(entry.get("rating_points", entry.get("score", 0))), 13.0, T.GOLD, 0.9, false)


## Marks a granted reward as seen; the grant itself already happened on the server.
func _acknowledge() -> void:
	var id: String = str(_season.get("id", ""))
	if id.is_empty():
		return
	await api.call("/seasons/%s/rewards/acknowledge" % id.uri_encode(), HTTPClient.METHOD_POST, {})


func _maybe_announcements() -> void:
	var id: String = str(_season.get("id", ""))
	if id.is_empty():
		return
	_seen_seasons[id] = true


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	SceneRouter.online(&"account")


func _exit_tree() -> void:
	_generation += 1
	if is_instance_valid(_timer):
		_timer.stop()
	if OnlineService.changed.is_connected(_on_online_changed):
		OnlineService.changed.disconnect(_on_online_changed)


## Season cosmetics live on the server only; never show their raw IDs, name the reward type instead.
static func reward_kind_key(cosmetic_id: String) -> String:
	for kind: String in ["badge", "frame", "avatar", "title"]:
		if cosmetic_id.ends_with("_" + kind):
			return "SEASON_REWARD_" + kind.to_upper()
	return "SEASON_REWARD_ITEM"

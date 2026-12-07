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
	var backdrop := PremiumBackdrop.new(&"settings")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(6))
	CP.header(content, "OS24_SEASONS_TITLE", handle_back)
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
	_scroll.resized.connect(_fit_height)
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


func _hero() -> void:
	_body.add_child(CP.hero("SeasonsHero", "laurel_trophy", "OS34_COMPETITIVE_SEASONS", "OS34_SEASONS_HERO_BODY", "calendar_hero"))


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
			_season_progress()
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
	_fit_height.call_deferred()


func _sign_in_notice() -> void:
	var actions: Array = [["SignIn", "OS34_SIGN_IN", _sign_in, true]]
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		actions.append(["CreateAccount", "OS34_CREATE_ACCOUNT", SceneRouter.auth.bind(&"register"), false])
	_body.add_child(CP.notice("SignInNotice", "laurel_trophy", "OS34_SIGN_IN_TITLE", "OS34_SIGN_IN_BODY", actions))


func _set_page(target: StringName) -> void:
	page = target
	_render()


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


## Active / finalizing season hero: number, name, status, remaining time and the season timeline bar.
func _active_card() -> GradientCard:
	var finalizing: bool = state == CP.SeasonState.FINALIZING
	var card := GradientCard.new(T.hero_purple(), Vector4(14, 12, 14, 12))
	card.name = "ActiveSeason"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(row)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", T.px(3))
	row.add_child(column)
	var number := T.label(card, "", 12.0, T.CYAN, 1.0)
	number.name = "SeasonNumber"
	number.text = tr("OS34_SEASON_NUMBER") % int(_season.get("season_number", 0))
	column.add_child(number)
	var title := CP.line(column, card, str(_season.get("title_key", "")), 21.0, T.TEXT, 1.0)
	title.name = "SeasonName"
	var pill := StatusPill.new(tr("OS34_FINALIZING" if finalizing else "OS34_ACTIVE_SEASON"),
		Color("#3A1D12") if finalizing else Color("#0F3A33"), T.WARNING if finalizing else T.MINT, T.TEXT, 11.0)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(pill)
	if finalizing:
		CP.line(column, card, "OS34_FINALIZING_BODY", 12.0, T.TEXT_SECONDARY)
	else:
		CP.line(column, card, "OS34_SEASON_ENDS_IN", 11.5, T.TEXT_SECONDARY)
		_countdown = T.label(card, "", 19.0, T.MINT, 1.0)
		_countdown.name = "CountdownValue"
		column.add_child(_countdown)
		_start_countdown(str(_season.get("ends_at", "")))
	var timeline := PremiumProgressBar.new(6.0)
	timeline.name = "SeasonTimeline"
	timeline.colors(T.CYAN, T.MAGENTA)
	column.add_child(timeline)
	var start: int = CP.iso_to_unix_ms(str(_season.get("starts_at", "")))
	var end: int = CP.iso_to_unix_ms(str(_season.get("ends_at", "")))
	var now: int = CP.iso_to_unix_ms(_server_time)
	timeline.ready.connect(func() -> void:
		timeline.configure(clampi(now - start, 0, maxi(1, end - start)) / 60000, maxi(1, (end - start) / 60000),
			not T.reduced_motion()), CONNECT_ONE_SHOT)
	var art := IllustratedIcon.new("calendar_hero", 72, {}, 1.15)
	row.add_child(art)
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
	if left == 0 and not _timer.is_stopped():
		_timer.stop()
		_load.call_deferred()


func _rewards_page() -> void:
	var panel: Array = CP.panel("SeasonRewardsPanel", "reward_star", "OS34_SEASON_REWARDS")
	_body.add_child(panel[0])
	var list: VBoxContainer = panel[1]
	if _season.is_empty():
		list.add_child(CP.inset_empty("rk_reward_chest", "OS34_NO_ACTIVE_SEASON", "OS34_REWARDS_NONE"))
		_body.add_child(CP.secondary_action("BackToSeasons", "rk_calendar_small", "OS34_BACK_TO_SEASONS", handle_back))
		return
	var rating: Dictionary = _me.get("rating", {}) if _me.get("rating") is Dictionary else {}
	var reward: Dictionary = _me.get("reward", {}) if _me.get("reward") is Dictionary else {}
	var status: String = str(_season.get("status", ""))
	if not rating.is_empty():
		CP.line(list, panel[0], tr("OS34_ELIGIBLE_MATCHES") % [int(rating.get("verified_matches", 0)),
			int(rating.get("eligibility_matches_required", 0))], 12.0, T.CYAN, 0.8, false)
	for entry: Variant in _rewards:
		if entry is Dictionary:
			list.add_child(_reward_card(entry, rating, reward, status))
	CP.line(list, panel[0], "OS34_REWARDS_AUTO", 11.5, T.TEXT_MUTED)
	if str(reward.get("status", "")) == "GRANTED":
		_acknowledge()


func _reward_card(entry: Dictionary, rating: Dictionary, reward: Dictionary, season_status: String) -> PanelContainer:
	var league: String = str(entry.get("league", "bronze"))
	var reward_state: CP.RewardState = CP.reward_state(league, rating, reward, season_status)
	var box := PanelContainer.new()
	box.name = "Reward_" + league
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#151935")
	style.border_color = T.league_color(league) if reward_state in [CP.RewardState.ELIGIBLE, CP.RewardState.GRANTED] \
		else Color("#2E3463")
	style.set_border_width_all(1)
	style.set_corner_radius_all(T.px(12))
	style.set_content_margin_all(T.px(8))
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(9))
	box.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.league_id = league
	badge.custom_minimum_size = Vector2.ONE * T.px(44)
	row.add_child(badge)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	CP.line(column, box, tr("OS34_LEAGUE_NAME") % CP.league_name(league), 14.0, T.TEXT, 0.9, false)
	var parts := PackedStringArray()
	for ladder: Variant in _leagues:
		if ladder is Dictionary and str(ladder.get("id", "")) == league:
			parts.append(tr("OS34_LEAGUE_RANGE_OPEN") % int(ladder.get("min_rp", 0)))
	if int(entry.get("sc", 0)) > 0:
		parts.append(tr("OS34_REWARD_SC") % int(entry.get("sc", 0)))
	for cosmetic: Variant in entry.get("cosmetics", []) if entry.get("cosmetics") is Array else []:
		var item: CosmeticDefinition = CosmeticService.catalog.get_item(str(cosmetic)) if CosmeticService.catalog != null else null
		parts.append(tr(item.title_key) if item != null else str(cosmetic))
	CP.line(column, box, " · ".join(parts), 11.5, T.TEXT_SECONDARY, 0.0, false)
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


## Tall phones: grow gaps and cards toward their spec maxima; short phones keep base sizes and scroll.
func _fit_height() -> void:
	if page != &"main" or not is_instance_valid(_body):
		return
	var state_card: Control = null
	for node_name: String in ["NoActiveSeason", "UpcomingSeason", "ActiveSeason"]:
		state_card = _body.find_child(node_name, false, false) as Control
		if state_card != null:
			break
	if state_card == null:
		return
	state_card.custom_minimum_size.y = 0
	var base: float = state_card.get_combined_minimum_size().y / T.UNIT
	var links: Array = _body.find_child("SeasonLinks", false, false).get_children() if _body.find_child("SeasonLinks", false, false) else []
	T.fit_tall(_body, _scroll.size.y - T.px(GLOW_ROOM * 2), Vector2(11, 14), [
		[[_body.find_child("SeasonsHero", false, false)], 96, 108], [[state_card], base, maxf(base, 210.0)],
		[links, 94, 104], [[_body.find_child("PlayRanked", false, false)], 52, 54]])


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

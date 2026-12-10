extends SafeScreen

## Ranked Play (OS-20 data, OS-34 premium layout): hero, league card, quick stats, recent games, Play Ranked,
## Leaderboards / Seasons. Pages: main, history (paginated rating events) and prep (ticket request).
## Everything shown comes from /ranked/me and /ranked/history; RP never changes on the client.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const CP = preload("res://ui/competition/competition_premium.gd")
const MAX_CONTENT_WIDTH: float = 1180.0
const GLOW_ROOM: float = 5.0
const RECENT_COUNT: int = 5

## API seam: defaults to OnlineService.call_api; tests and captures pass a fake with the same signature.
var api: Callable
var page: StringName = &"main"
var _body: VBoxContainer
var _scroll: ScrollContainer
var _status: Label
var _generation: int
var _profile: Dictionary = {}
var _history_items: Array = []
var _next_cursor: String = ""
var _starting: bool = false
var _signed_in: bool = false


func _ready() -> void:
	super()
	if not api.is_valid():
		api = OnlineService.call_api
	var backdrop := PremiumBackdrop.new(&"settings")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(6))
	CP.header(content, "OS34_RANKED_PLAY", handle_back)
	_scroll = ScrollContainer.new()
	_scroll.name = "RankedScroll"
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
	_body.name = "RankedBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(10))
	pad.add_child(_body)
	_scroll.resized.connect(_fit_width.bind(pad))
	_scroll.resized.connect(_fit_height)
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


## Only a change of account reloads; routine status updates must not restart requests.
func _on_online_changed() -> void:
	var signed_in: bool = not OnlineService.player.is_empty()
	if signed_in != _signed_in:
		_signed_in = signed_in
		page = &"main"
		_load()


func handle_back() -> void:
	var dialog := find_child("LeagueInfoDialog", false, false) as SettingsDialog
	if dialog != null:
		dialog.close()
		return
	if page != &"main":
		page = &"main"
		_generation += 1
		_starting = false
		_render()
		return
	SceneRouter.competition()


func _clear() -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_status = null


func _hero() -> void:
	_body.add_child(CP.hero("RankedHero", "laurel_target", "OS34_RANKED_COMPETITION", "OS34_RANKED_HERO_BODY", "crown_purple"))


func _load() -> void:
	_generation += 1
	_clear()
	_hero()
	if not OnlineService.enabled("FEATURE_RANKED_PLAY"):
		_body.add_child(CP.notice("Unavailable", "laurel_target", "OS34_UNAVAILABLE_TITLE", "OS34_UNAVAILABLE_BODY", []))
		return
	if OnlineService.player.is_empty():
		_sign_in_notice()
		return
	CP.skeleton(_body, [112, 56, 120, 52])
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/ranked/me")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_failure(reply.code)
		return
	_profile = reply.data
	_render()


func _sign_in_notice() -> void:
	var actions: Array = [["SignIn", "OS34_SIGN_IN", _sign_in, true]]
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		actions.append(["CreateAccount", "OS34_CREATE_ACCOUNT", SceneRouter.auth.bind(&"register"), false])
	_body.add_child(CP.notice("SignInNotice", "laurel_trophy", "OS34_SIGN_IN_TITLE", "OS34_SIGN_IN_BODY", actions))


func _failure(code: String) -> void:
	_clear()
	_hero()
	if code in ["AUTH_REQUIRED", "UNAUTHORIZED"]:
		_sign_in_notice()
		return
	if code == "FEATURE_DISABLED":
		_body.add_child(CP.notice("Unavailable", "laurel_target", "OS34_UNAVAILABLE_TITLE", "OS34_UNAVAILABLE_BODY", []))
		return
	var offline: bool = code in ["OFFLINE", "NETWORK_ERROR"]
	_body.add_child(CP.notice("Offline" if offline else "Error", "controller_purple",
		"OS34_OFFLINE_TITLE" if offline else "OS34_ERROR_TITLE",
		"OS34_OFFLINE_BODY" if offline else CP.error_key(code), [["Retry", "OS34_RETRY", _load, true]]))


func _render() -> void:
	_clear()
	match page:
		&"history":
			_history_page()
		&"prep":
			_prep_page()
		_:
			_main_page()


func _main_page() -> void:
	_hero()
	var league: String = str(_profile.get("league", "bronze"))
	_body.add_child(CP.league_card(league, CP.league_progress(_profile), _show_leagues))
	_season_strip()
	var stats: Dictionary = CP.stat_texts(_profile)
	CP.row_of(_body, "QuickStats", [
		CP.stat_card("Games", "controller_mint", stats["games"], "OS34_GAMES", T.CYAN),
		CP.stat_card("Accuracy", "target_pink", stats["accuracy"], "OS34_ACCURACY", T.PINK),
		CP.stat_card("Reaction", "bolt_yellow", stats["reaction"], "OS34_REACTION", T.GOLD),
	])
	var recent: Array = CP.panel("RecentGames", "clock_purple", "OS34_RECENT_GAMES", _open_history)
	_body.add_child(recent[0])
	_recent(recent[0], recent[1])
	_body.add_child(CP.primary_action("PlayRanked", "OS34_PLAY_RANKED", _play))
	_status = CP.line(_body, self, "", 12.0, T.WARNING)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.visible = false
	var links: Array = [CP.secondary_action("Leaderboards", "trophy_purple", "OS34_LEADERBOARDS", SceneRouter.competition_leaderboards)]
	if OnlineService.enabled("FEATURE_SEASONS"):
		links.append(CP.secondary_action("Seasons", "rk_calendar_small", "OS34_SEASONS", SceneRouter.season_dashboard))
	CP.row_of(_body, "Links", links)
	_fit_height.call_deferred()


## Compact line about the active season, only when the server reports one.
func _season_strip() -> void:
	if not OnlineService.enabled("FEATURE_SEASONS"):
		return
	var slot := VBoxContainer.new()
	slot.name = "SeasonStrip"
	_body.add_child(slot)
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/seasons/current")
	if generation != _generation or not is_instance_valid(slot):
		return
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("season") is Dictionary:
		slot.queue_free()
		return
	var season: Dictionary = reply.data["season"]
	if str(season.get("status", "")) != "ACTIVE":
		slot.queue_free()
		return
	var remaining: int = CP.remaining_ms(str(season.get("ends_at", "")), str(reply.data.get("server_time", "")), 0)
	var pill := StatusPill.new("%s · %s · %s" % [tr("OS34_ACTIVE_SEASON"), tr(str(season.get("title_key", ""))),
		CP.format_countdown(remaining)], Color("#24163F"), T.PURPLE_LIGHT, T.TEXT, 11.5)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.add_child(pill)
	_fit_height.call_deferred()


func _recent(card: GradientCard, list: VBoxContainer) -> void:
	CP.skeleton(list, [40])
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/ranked/history")
	if generation != _generation or not is_instance_valid(list):
		return
	for child: Node in list.get_children():
		child.queue_free()
	var items: Array = reply.data.get("items", []) if reply.ok() and reply.data is Dictionary and reply.data.get("items") is Array else []
	_history_items = items.duplicate()
	_next_cursor = str(reply.data.get("next_cursor", "")) if reply.ok() and reply.data is Dictionary and reply.data.get("next_cursor") is String else ""
	var view_all := card.find_child("ViewAll", true, false) as Control
	if view_all != null:
		view_all.visible = not items.is_empty()
	if not reply.ok():
		list.add_child(CP.inset_empty("controller_purple", "OS34_ERROR_TITLE", CP.error_key(reply.code)))
		return
	if items.is_empty():
		list.add_child(CP.inset_empty("controller_purple", "OS34_NO_RANKED_YET", "OS34_NO_RANKED_BODY"))
		return
	for index: int in mini(items.size(), RECENT_COUNT):
		if items[index] is Dictionary:
			list.add_child(CP.history_row(items[index]))
	_fit_height.call_deferred()


func _open_history() -> void:
	page = &"history"
	_render()


## Full history: the server pages 20 events at a time; "Load more" asks for the next cursor only.
func _history_page() -> void:
	var panel: Array = CP.panel("RankedHistory", "clock_purple", "OS34_RANKED_HISTORY")
	_body.add_child(panel[0])
	var list: VBoxContainer = panel[1]
	for item: Variant in _history_items:
		if item is Dictionary:
			list.add_child(CP.history_row(item))
	if _history_items.is_empty():
		list.add_child(CP.inset_empty("controller_purple", "OS34_NO_RANKED_YET", "OS34_NO_RANKED_BODY"))
	if not _next_cursor.is_empty():
		_body.add_child(CP.secondary_action("LoadMore", "clock_purple", "OS34_LOAD_MORE", _load_more))


func _load_more() -> void:
	var button := _body.find_child("LoadMore", false, false) as Button
	if button != null:
		button.disabled = true
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/ranked/history?cursor=" + _next_cursor.uri_encode())
	if generation != _generation:
		return
	if reply.ok() and reply.data is Dictionary and reply.data.get("items") is Array:
		_history_items.append_array(reply.data["items"])
		_next_cursor = str(reply.data.get("next_cursor")) if reply.data.get("next_cursor") is String else ""
	elif button != null:
		button.disabled = false
		return
	_render()


## Play Ranked: account, feature and connection checks first; a run is requested only from the prep page.
func _play() -> void:
	if _starting:
		return
	if OnlineService.player.is_empty():
		_sign_in()
		return
	if not OnlineService.enabled("FEATURE_RANKED_PLAY"):
		_say("OS34_UNAVAILABLE_BODY")
		return
	if OnlineService.state == OnlineService.State.DEGRADED:
		_say("OS34_OFFLINE_BODY")
		return
	page = &"prep"
	_render()


func _prep_page() -> void:
	var card := CP.state_card("MatchPrep", "laurel_target", "OS20_MATCH_PREP", "OS34_MATCH_RULES")
	_body.add_child(card)
	CP.line(card.content.get_node("Column") as VBoxContainer, card, "OS34_RULE_ABANDON", 12.0, T.TEXT_MUTED) \
		.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(QuickHelpSheet.pre_match_button(self))
	_body.add_child(CP.primary_action("StartMatch", "OS20_START_MATCH", _start_ticket))
	_status = CP.line(_body, self, "", 12.0, T.WARNING)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.visible = false
	_body.add_child(CP.secondary_action("BackToRanked", "controller_purple", "OS34_RANKED_PLAY", handle_back))


## Existing OS-20.1 ticket flow; one request at a time so a double tap never creates two runs.
func _start_ticket() -> void:
	if _starting:
		return
	_starting = true
	var start := _body.find_child("StartMatch", false, false) as Button
	if start != null:
		start.disabled = true
	_say("OS34_STARTING", T.TEXT_SECONDARY)
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/competitive-runs/start", HTTPClient.METHOD_POST, {
		"mode_id": "ranked",
		"duration_ms": RankedCatalog.SESSION_DURATION_MS,
		"ruleset_version": RankedCatalog.VERSION,
		"client_version": str(ProjectSettings.get_setting("application/config/version", "1.0")),
		"capability_partition": "one_handed",
		"assistance_partition": "standard",
	})
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_starting = false
		if start != null:
			start.disabled = false
		_say(CP.error_key(reply.code))
		return
	if not SceneRouter.ranked(reply.data):
		_starting = false
		if start != null:
			start.disabled = false
		_say("OS10_TICKET_INVALID")


func _say(key: String, color: Color = T.WARNING) -> void:
	if not is_instance_valid(_status):
		return
	_status.text = key
	_status.add_theme_color_override("font_color", color)
	_status.visible = not key.is_empty()


## League overview: every server league with its range, the player's current one highlighted, and the rules.
func _show_leagues() -> void:
	var dialog := SettingsDialog.new("OS34_LEAGUE_INFO")
	dialog.name = "LeagueInfoDialog"
	add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.name = "LeagueScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(T.px(430), size.y * 0.6)
	dialog.body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", T.px(6))
	scroll.add_child(list)
	var current: String = str(_profile.get("league", "bronze"))
	var leagues: Array = _profile.get("leagues", []) if _profile.get("leagues") is Array else []
	for entry: Variant in leagues:
		if entry is Dictionary:
			list.add_child(_league_row(entry, current))
	for key: String in ["OS34_RULE_EARN", "OS34_RULE_LEAGUES", "OS34_RULE_ABANDON", "OS34_RULE_VERIFY", "OS34_RULE_SEASONS"]:
		CP.line(list, dialog, key, 12.0, T.TEXT_SECONDARY)
	dialog.button("OS33_CLOSE", false, dialog.close)


func _league_row(entry: Dictionary, current: String) -> PanelContainer:
	var id: String = str(entry.get("id", "bronze"))
	var here: bool = id == current
	var reached: bool = CP.league_index(id) <= CP.league_index(current)
	var box := PanelContainer.new()
	box.name = "League_" + id
	var style := StyleBoxFlat.new()
	style.bg_color = Color(T.league_color(id), 0.16) if here else Color("#151935")
	style.border_color = T.league_color(id) if here else Color("#2E3463")
	style.set_border_width_all(2 if here else 1)
	style.set_corner_radius_all(T.px(12))
	style.set_content_margin_all(T.px(6))
	box.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(8))
	box.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.league_id = id
	badge.custom_minimum_size = Vector2.ONE * T.px(38)
	row.add_child(badge)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	CP.line(column, box, tr("OS34_LEAGUE_NAME") % CP.league_name(id), 14.0, T.TEXT, 0.9, false)
	var max_rp: Variant = entry.get("max_rp")
	CP.line(column, box, (tr("OS34_LEAGUE_RANGE") % [int(entry.get("min_rp", 0)), int(max_rp)]) if max_rp != null \
		else tr("OS34_LEAGUE_RANGE_OPEN") % int(entry.get("min_rp", 0)), 11.5, T.TEXT_SECONDARY, 0.0, false)
	var state := T.label(box, "OS34_CURRENT" if here else ("OS34_REACHED" if reached else "OS34_LOCKED"), 11.5,
		T.MINT if here else (T.TEXT_SECONDARY if reached else T.TEXT_MUTED), 0.8)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(state)
	return box


## Tall phones: grow gaps and the main cards toward their spec maxima instead of one empty band above
## the navigation; short phones keep base sizes and scroll.
func _fit_height() -> void:
	if page != &"main" or not is_instance_valid(_body) or _body.find_child("LeagueCard", false, false) == null:
		return
	var stats: Array = _body.find_child("QuickStats", false, false).get_children() if _body.find_child("QuickStats", false, false) else []
	var links: Array = _body.find_child("Links", false, false).get_children() if _body.find_child("Links", false, false) else []
	T.fit_tall(_body, _scroll.size.y - T.px(GLOW_ROOM * 2), Vector2(10, 14), [
		[[_body.find_child("RankedHero", false, false)], 96, 108], [[_body.find_child("LeagueCard", false, false)], 112, 126],
		[stats, 56, 64], [[_body.find_child("PlayRanked", false, false)], 52, 54], [links, 48, 52]])


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_load()


func _exit_tree() -> void:
	_generation += 1
	if OnlineService.changed.is_connected(_on_online_changed):
		OnlineService.changed.disconnect(_on_online_changed)

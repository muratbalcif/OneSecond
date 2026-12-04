extends SafeScreen

const PERIODS: Array[String] = ["all_time", "weekly", "daily"]

var _header: LeaderboardHeader
var _status: ArenaStatusIndicator
var _context: Label
var _scope_selector: LeaderboardScopeSelector
var _metric_selector: LeaderboardMetricSelector
var _period_selector: LeaderboardPeriodSelector
var _period_row: HBoxContainer
var _filter_button: Button
var _chips: HBoxContainer
var _list: VBoxContainer
var _podium: LeaderboardPodium
var _empty: LeaderboardEmptyState
var _skeleton: LeaderboardSkeleton
var _footer: LeaderboardCurrentPlayerCard
var _sheet: LeaderboardFilterSheet

var _scope: String = "global"
var _board: String = "score"
var _mode: String = "classic"
var _period: String = "all_time"
var _duration: int = 1000
var _generation: int
var _loading: bool
var _boards: Dictionary = {}
var _self_entry: Dictionary = {}
var _has_rows: bool = false


func _ready() -> void:
	super()
	content.add_theme_constant_override("separation", ArenaDesignTokens.SECTION_SPACING)
	_header = LeaderboardHeader.new()
	_header.back_pressed.connect(SceneRouter.competition)
	_header.refresh_pressed.connect(_reload)
	content.add_child(_header)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	content.add_child(status_row)
	_status = ArenaStatusIndicator.new()
	status_row.add_child(_status)
	_context = Label.new()
	_context.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_context.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_context.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	_context.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_TERTIARY)
	status_row.add_child(_context)
	OnlineService.changed.connect(_on_online_changed)
	_scope_selector = LeaderboardScopeSelector.new()
	_scope_selector.scope_changed.connect(_select_scope)
	content.add_child(_scope_selector)
	_metric_selector = LeaderboardMetricSelector.new()
	_metric_selector.metric_changed.connect(_select_board)
	content.add_child(_metric_selector)
	_period_row = HBoxContainer.new()
	_period_row.add_theme_constant_override("separation", ArenaDesignTokens.FILTER_SPACING)
	content.add_child(_period_row)
	_period_selector = LeaderboardPeriodSelector.new()
	_period_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_period_selector.period_changed.connect(_select_period)
	_period_row.add_child(_period_selector)
	_filter_button = _icon_button(ArcadeIcons.texture(&"settings"), "LB_FILTERS_TITLE", _open_filters)
	_period_row.add_child(_filter_button)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	content.add_child(_chips)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	scroll.add_child(_list)
	_podium = LeaderboardPodium.new()
	_list.add_child(_podium)
	_skeleton = LeaderboardSkeleton.new()
	_list.add_child(_skeleton)
	_empty = LeaderboardEmptyState.new()
	_empty.action_pressed.connect(_on_empty_action)
	_list.add_child(_empty)
	_footer = LeaderboardCurrentPlayerCard.new()
	_footer.visible = false
	content.add_child(_footer)
	_sheet = LeaderboardFilterSheet.new()
	_sheet.applied.connect(_on_filters_applied)
	add_child(_sheet)
	_rebuild_controls()
	_reload()


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(
			Color("#090A11") if SettingsService.high_contrast else ArenaDesignTokens.BACKGROUND)


func _on_online_changed() -> void:
	if _status != null:
		_status.refresh()


func _rebuild_controls() -> void:
	var scopes: Array[String] = []
	if OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"):
		scopes.append("global")
	if OnlineService.enabled("FEATURE_COUNTRY_LEADERBOARDS"):
		scopes.append("country")
	if OnlineService.enabled("FEATURE_FRIENDS"):
		scopes.append("friends")
	if scopes.is_empty():
		_scope_selector.visible = false
	else:
		_scope_selector.visible = true
		if not scopes.has(_scope):
			_scope = scopes[0]
		_scope_selector.apply_scopes(scopes, _scope)
	var boards: Array[String] = ["score"]
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		boards.append("rp")
	if not boards.has(_board):
		_board = boards[0]
	_metric_selector.apply_boards(boards, _board)
	var score_board: bool = _board == "score"
	_period_row.visible = score_board
	_filter_button.visible = score_board
	if score_board:
		if _mode == "daily":
			_period = "daily"
		_period_selector.apply_periods(PERIODS, _period)
		_period_selector.visible = _mode != "daily"
	_refresh_chips()
	_refresh_context()


func _available_modes() -> Array[String]:
	var modes: Array[String] = ["classic", "survival", "extreme"]
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		modes.append("ranked")
	if OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"):
		modes.append("daily")
	return modes


func _refresh_chips() -> void:
	for child: Node in _chips.get_children():
		child.queue_free()
	if _board != "score":
		_chips.visible = false
		return
	_chips.visible = true
	_chips.add_child(_chip("MODE_%s" % _mode.to_upper()))
	if _mode != "extreme" and _mode != "ranked" and _mode != "daily":
		_chips.add_child(_chip(str(RoundDuration.label_key(_duration))))
	var crumb := Label.new()
	crumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crumb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	crumb.text = "%s · %s" % [tr("OS19_SCOPE_%s" % _scope.to_upper()), tr("OS19_PERIOD_%s" % _period.to_upper())]
	crumb.add_theme_font_size_override("font_size", ArenaDesignTokens.CHIP_TEXT)
	crumb.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_TERTIARY)
	_chips.add_child(crumb)


func _chip(key: String) -> PanelContainer:
	var wrap := PanelContainer.new()
	wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SELECTED_BACKGROUND, ArenaDesignTokens.PRIMARY, ArenaDesignTokens.CHIP_RADIUS, 12))
	var label := Label.new()
	label.text = key
	label.add_theme_font_size_override("font_size", ArenaDesignTokens.CHIP_TEXT)
	label.add_theme_color_override("font_color", ArenaDesignTokens.SELECTED_TEXT)
	wrap.add_child(label)
	return wrap


func _refresh_context() -> void:
	if _board == "rp":
		_context.text = "LB_CONTEXT_RANKED"
	else:
		_context.text = "LB_CONTEXT_GLOBAL" if _scope == "global" else ("LB_CONTEXT_COUNTRY" if _scope == "country" else "LB_CONTEXT_FRIENDS")


func _select_scope(value: String) -> void:
	_scope = value
	_rebuild_controls()
	_reload()


func _select_board(value: String) -> void:
	_board = value
	if _board == "rp":
		_period = "all_time"
	_rebuild_controls()
	_reload()


func _select_period(value: String) -> void:
	_period = value
	_rebuild_controls()
	_reload()


func _open_filters() -> void:
	var show_duration: bool = _mode != "extreme" and _mode != "ranked" and _mode != "daily"
	_sheet.open(_available_modes(), _mode, _duration, show_duration)


func _on_filters_applied(mode: String, duration_ms: int) -> void:
	_mode = mode
	_duration = duration_ms
	if _mode == "ranked":
		_duration = 2000
	elif _mode == "daily":
		_duration = RankedCatalog.SESSION_DURATION_MS
		_period = "daily"
	elif _mode == "extreme":
		_duration = 1000
	_rebuild_controls()
	_reload()


func _partition() -> Dictionary:
	if _board == "rp":
		return {"board": "rp", "scope": _scope, "period": "all_time"}
	var duration: int = 1000 if _mode == "extreme" else (2000 if _mode == "ranked" else _duration)
	var query: Dictionary = {
		"board": "score",
		"scope": _scope,
		"mode_id": _mode,
		"duration_ms": duration,
		"period": _period,
		"ruleset_version": 1,
		"capability_partition": "one_handed",
		"assistance_partition": "standard",
	}
	if _mode == "daily":
		query["duration_ms"] = RankedCatalog.SESSION_DURATION_MS
		query["ruleset_version"] = RankedCatalog.VERSION
		query["period"] = "daily"
		var day: Dictionary = Time.get_datetime_dict_from_system(true)
		query["challenge_id"] = "ranked-daily:%04d-%02d-%02d:v%d:%d:one_handed" % [
			int(day.year), int(day.month), int(day.day),
			RankedCatalog.VERSION, RankedCatalog.SESSION_DURATION_MS,
		]
	return query


func _reload() -> void:
	if _loading:
		return
	_generation += 1
	_self_entry.clear()
	_footer.clear_entry()
	_has_rows = false
	_clear_rows(false)
	if _scope == "friends" and not OnlineService.enabled("FEATURE_FRIENDS"):
		_show_empty("LB_EMPTY_TITLE", "OS19_FRIENDS_COMING", "")
		return
	if not OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS") and _scope != "friends":
		_show_empty("LB_EMPTY_TITLE", "OS19_LEADERBOARDS_DISABLED", "")
		return
	if OnlineService.player.is_empty():
		_show_empty("LB_EMPTY_TITLE", "OS10_AUTH_REQUIRED", "OS10_SIGN_IN")
		return
	var query: Dictionary = _partition()
	var cache_key: String = str(OnlineService.player.get("id", "")) + JSON.stringify(query)
	if _boards.has(cache_key):
		_render_board(_boards[cache_key], true)
	else:
		_skeleton.visible = true
		_empty.hide_message()
		_podium.visible = false
	_load_board(query, cache_key, _generation)


func _load_board(query: Dictionary, cache_key: String, generation: int, cursor: String = "") -> void:
	_loading = true
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/leaderboards" + OnlineService.query(query if cursor.is_empty() else _with_cursor(query, cursor)))
	_loading = false
	if generation != _generation or not is_instance_valid(_list):
		return
	_skeleton.visible = false
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("entries") is Array:
		if cursor.is_empty():
			_show_empty("LB_EMPTY_TITLE", _error_key(reply.code), "OS19_RETRY")
		return
	if cursor.is_empty():
		_boards[cache_key] = reply.data
		_clear_rows(true)
	else:
		_remove_more_buttons()
	_render_board(reply.data, cursor.is_empty())
	var next_cursor: String = str(reply.data.get("next_cursor", ""))
	if not next_cursor.is_empty() and next_cursor != "<null>":
		_remove_more_buttons()
		var more := Button.new()
		more.name = "LoadMore"
		more.text = "OS19_MORE"
		more.custom_minimum_size.y = 88
		more.pressed.connect(func() -> void:
			if _loading:
				return
			_load_board(query, cache_key, generation, next_cursor))
		_style_secondary_button(more)
		_list.add_child(more)
	if cursor.is_empty():
		_load_self(query, generation)


func _with_cursor(query: Dictionary, cursor: String) -> Dictionary:
	var request: Dictionary = query.duplicate()
	request["cursor"] = cursor
	return request


func _load_self(query: Dictionary, generation: int) -> void:
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/leaderboards/me" + OnlineService.query(query))
	if generation != _generation or not is_instance_valid(_footer):
		return
	if not reply.ok() or not reply.data is Dictionary:
		return
	var entries: Variant = reply.data.get("entries")
	if entries is Array and not entries.is_empty() and entries[0] is Dictionary:
		_self_entry = entries[0]
		_footer.show_entry(_self_entry, _score_text(_self_entry))


func _render_board(board: Dictionary, with_podium: bool) -> void:
	var entries: Array = board["entries"]
	_empty.hide_message()
	_skeleton.visible = false
	if entries.is_empty() and with_podium:
		_show_empty_for_filters()
		return
	_has_rows = true
	if with_podium:
		_podium.show_entries(entries.slice(0, mini(3, entries.size())), _score_text)
		_add_column_header()
	for index: int in range(3 if with_podium else 0, entries.size()):
		if entries[index] is Dictionary:
			var row := LeaderboardPlayerRow.new()
			_list.add_child(row)
			row.configure(entries[index], _score_text(entries[index]), false)


func _add_column_header() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	_list.add_child(header)
	var left := Label.new()
	left.text = "LB_COLUMN_PLAYER"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	left.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_TERTIARY)
	header.add_child(left)
	var right := Label.new()
	right.text = "LB_COLUMN_SCORE" if _board == "score" else "OS20_BOARD_RP"
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	right.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_TERTIARY)
	header.add_child(right)


func _score_text(entry: Dictionary) -> String:
	return WalletChip.grouped(int(entry.get("score", 0)))


func _clear_rows(keep_shell: bool) -> void:
	for child: Node in _list.get_children():
		if child == _podium or child == _skeleton or child == _empty:
			continue
		child.queue_free()
	if not keep_shell:
		_podium.visible = false
		_skeleton.visible = false
		_empty.hide_message()


func _remove_more_buttons() -> void:
	for child: Node in _list.get_children():
		if child is Button and child.name == "LoadMore":
			child.queue_free()


func _show_empty(title_key: String, body_key: String, action_key: String) -> void:
	_clear_rows(false)
	_skeleton.visible = false
	_podium.visible = false
	_empty.show_message(title_key, body_key, action_key)


func _show_empty_for_filters() -> void:
	var action: String = ""
	var body: String = "LB_EMPTY_SCORE"
	if _board == "rp":
		body = "LB_EMPTY_RP"
		if OnlineService.enabled("FEATURE_RANKED_PLAY"):
			action = "OS19_PLAY_RANKED"
	elif _scope == "friends":
		body = "LB_EMPTY_FRIENDS"
		action = "OS19_FRIENDS"
	elif _mode == "daily":
		body = "LB_EMPTY_DAILY"
		action = "OS19_DAILY"
	else:
		action = "LB_PLAY_MODE"
	_show_empty("LB_EMPTY_TITLE", body, action)


func _on_empty_action() -> void:
	match _empty.action_key:
		"OS10_SIGN_IN":
			_sign_in()
		"OS19_RETRY":
			_reload()
		"OS19_PLAY_RANKED":
			if OnlineService.enabled("FEATURE_RANKED_PLAY"):
				SceneRouter.ranked_dashboard()
		"OS19_FRIENDS":
			SceneRouter.friends_dashboard()
		"OS19_DAILY":
			SceneRouter.daily_dashboard()
		"LB_PLAY_MODE":
			if _mode == "ranked" and OnlineService.enabled("FEATURE_RANKED_PLAY"):
				SceneRouter.ranked_dashboard()
			else:
				SceneRouter.configure_mode(StringName(_mode))


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_reload()


static func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_LEADERBOARDS_DISABLED"
	return "OS19_REQUEST_FAILED"


func _icon_button(icon: Texture2D, key: String, run: Callable) -> Button:
	var button := Button.new()
	button.flat = false
	button.icon = icon
	button.expand_icon = true
	button.custom_minimum_size = Vector2(ArenaDesignTokens.PERIOD_SELECTOR_HEIGHT, ArenaDesignTokens.PERIOD_SELECTOR_HEIGHT)
	button.add_theme_constant_override("icon_max_width", 40)
	button.tooltip_text = tr(key)
	button.accessibility_name = button.tooltip_text
	button.pressed.connect(run)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = ArenaDesignTokens.SURFACE
		fill.border_color = ArenaDesignTokens.BORDER
		fill.set_border_width_all(ArenaDesignTokens.BORDER_WIDTH)
		fill.set_corner_radius_all(ArenaDesignTokens.FILTER_RADIUS)
		fill.set_content_margin_all(16)
		button.add_theme_stylebox_override(state, fill)
	return button


func _style_secondary_button(button: Button) -> void:
	button.add_theme_font_size_override("font_size", ArenaDesignTokens.BUTTON_TEXT)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		var fill := StyleBoxFlat.new()
		fill.bg_color = ArenaDesignTokens.SURFACE
		fill.border_color = ArenaDesignTokens.BORDER
		fill.set_border_width_all(ArenaDesignTokens.BORDER_WIDTH)
		fill.set_corner_radius_all(ArenaDesignTokens.RADIUS_MD)
		fill.set_content_margin_all(16)
		button.add_theme_stylebox_override(state, fill)
	for state: String in ["", "_hover", "_pressed", "_focus", "_hover_pressed"]:
		button.add_theme_color_override("font%s_color" % state, ArenaDesignTokens.TEXT_PRIMARY)

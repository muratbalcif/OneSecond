extends SafeScreen

const MODES: Array[String] = ["classic", "survival", "extreme", "ranked", "daily"]
const PERIODS: Array[String] = ["all_time", "weekly", "daily"]
var _layout: VBoxContainer
var _filters: VBoxContainer
var _list: VBoxContainer
var _footer: PanelContainer
var _status: Label
var _scope: String = "global"
var _board: String = "score"
var _mode: String = "classic"
var _period: String = "all_time"
var _duration: int = 1000
var _generation: int
var _loading: bool
var _boards: Dictionary = {}
var _self_entry: Dictionary = {}


func _ready() -> void:
	super()
	header("OS19_LEADERBOARDS", SceneRouter.competition)
	_status = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	OnlineService.changed.connect(_update_status)
	_update_status()
	_layout = VBoxContainer.new()
	_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_theme_constant_override("separation", 16)
	content.add_child(_layout)
	_filters = VBoxContainer.new()
	_filters.add_theme_constant_override("separation", 12)
	_layout.add_child(_filters)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_layout.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)
	_footer = PanelContainer.new()
	_footer.visible = false
	_layout.add_child(_footer)
	_rebuild_filters()
	_reload()


func _update_status() -> void:
	_status.text = OnlineService.status_key()


func _rebuild_filters() -> void:
	for child: Node in _filters.get_children():
		child.queue_free()
	if not OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"):
		ProgressionWidgets.text(_filters, "OS19_LEADERBOARDS_DISABLED")
		return
	var scopes: Array[String] = []
	if OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"):
		scopes.append("global")
	if OnlineService.enabled("FEATURE_COUNTRY_LEADERBOARDS"):
		scopes.append("country")
	if OnlineService.enabled("FEATURE_FRIENDS"):
		scopes.append("friends")
	if scopes.is_empty():
		ProgressionWidgets.text(_filters, "OS19_LEADERBOARDS_DISABLED")
		return
	if not scopes.has(_scope):
		_scope = scopes[0]
	_chip_row(scopes, "OS19_SCOPE_", _scope, _select_scope)
	var boards: Array[String] = ["score"]
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		boards.append("rp")
	_chip_row(boards, "OS20_BOARD_", _board, _select_board)
	if _board == "rp":
		_period = "all_time"
	else:
		_chip_row(PERIODS, "OS19_PERIOD_", _period, _select_period)
		var modes: Array[String] = ["classic", "survival", "extreme", "ranked"]
		if OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"):
			modes.append("daily")
		_chip_row(modes, "MODE_", _mode, _select_mode)
		if _mode == "ranked":
			_duration = 2000
		elif _mode == "daily":
			_duration = RankedCatalog.SESSION_DURATION_MS
			_period = "daily"
		elif _mode != "extreme":
			var selector := DurationSelector.new()
			selector.selected_ms = _duration
			selector.duration_changed.connect(func(value: int) -> void:
				_duration = value
				_reload())
			_filters.add_child(selector)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	_filters.add_child(actions)
	ProgressionWidgets.action(actions, "OS19_REFRESH", _reload)


func _chip_row(values: Array[String], prefix: String, picked: String, callback: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_filters.add_child(row)
	for value: String in values:
		var chip := ArcadeButton.new()
		chip.text = prefix + value.to_upper()
		chip.custom_minimum_size = Vector2(0, 96)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.primary = value == picked
		chip.pressed.connect(callback.bind(value))
		row.add_child(chip)


func _select_scope(value: String) -> void:
	_scope = value
	_rebuild_filters()
	_reload()


func _select_board(value: String) -> void:
	_board = value
	_rebuild_filters()
	_reload()


func _select_period(value: String) -> void:
	_period = value
	_rebuild_filters()
	_reload()


func _select_mode(value: String) -> void:
	_mode = value
	if _mode == "ranked":
		_duration = 2000
	_rebuild_filters()
	_reload()


func _partition() -> Dictionary:
	if _board == "rp":
		return {"board": "rp", "scope": _scope, "period": "all_time"}
	var duration: int = 1000 if _mode == "extreme" else (2000 if _mode == "ranked" else _duration)
	var ruleset: int = 1
	var query: Dictionary = {
		"board": "score",
		"scope": _scope,
		"mode_id": _mode,
		"duration_ms": duration,
		"period": _period,
		"ruleset_version": ruleset,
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
	_footer.visible = false
	for child: Node in _list.get_children():
		child.queue_free()
	if _scope == "friends":
		if not OnlineService.enabled("FEATURE_FRIENDS"):
			_empty("OS19_FRIENDS_COMING")
			return
	elif not OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"):
		_empty("OS19_LEADERBOARDS_DISABLED")
		return
	if OnlineService.player.is_empty():
		_empty("OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_list, "OS10_SIGN_IN", _sign_in, true)
		return
	var query: Dictionary = _partition()
	var cache_key: String = str(OnlineService.player.get("id", "")) + JSON.stringify(query)
	if _boards.has(cache_key):
		_render_board(_boards[cache_key], true)
	_load_board(query, cache_key, _generation)


func _load_board(query: Dictionary, cache_key: String, generation: int, cursor: String = "") -> void:
	_loading = true
	var loading: Label = ProgressionWidgets.text(_list, "OS19_LOADING")
	var request: Dictionary = query.duplicate()
	if not cursor.is_empty():
		request["cursor"] = cursor
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/leaderboards" + OnlineService.query(request))
	_loading = false
	if generation != _generation or not is_instance_valid(_list):
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("entries") is Array:
		_empty(_error_key(reply.code))
		ProgressionWidgets.action(_list, "OS19_RETRY", _reload, true)
		return
	if cursor.is_empty():
		_boards[cache_key] = reply.data
		for child: Node in _list.get_children():
			child.queue_free()
	_render_board(reply.data, cursor.is_empty())
	var next_cursor: String = str(reply.data.get("next_cursor", ""))
	if not next_cursor.is_empty() and next_cursor != "<null>":
		ProgressionWidgets.action(_list, "OS19_MORE", func() -> void:
			if _loading:
				return
			_load_board(query, cache_key, generation, next_cursor))
	if cursor.is_empty():
		_load_self(query, generation)


func _load_self(query: Dictionary, generation: int) -> void:
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/leaderboards/me" + OnlineService.query(query))
	if generation != _generation or not is_instance_valid(_footer):
		return
	if not reply.ok() or not reply.data is Dictionary:
		return
	var entries: Variant = reply.data.get("entries")
	if entries is Array and not entries.is_empty() and entries[0] is Dictionary:
		_self_entry = entries[0]
		_show_self_card()


func _render_board(board: Dictionary, with_podium: bool) -> void:
	var entries: Array = board["entries"]
	if entries.is_empty() and with_podium:
		_empty("OS19_EMPTY_LEADERBOARD")
		return
	if with_podium and entries.size() > 0:
		_podium(entries)
	for index: int in range(3 if with_podium else 0, entries.size()):
		if entries[index] is Dictionary:
			_row(_list, entries[index], false)


func _podium(entries: Array) -> void:
	var podium := HBoxContainer.new()
	podium.add_theme_constant_override("separation", 12)
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	_list.add_child(podium)
	var order: Array[int] = [1, 0, 2]
	for slot: int in order:
		if slot >= entries.size() or not entries[slot] is Dictionary:
			continue
		var card := ArcadeCard.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 260 if slot == 0 else 220
		podium.add_child(card)
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 6)
		card.add_child(column)
		var medal := Label.new()
		medal.text = ["OS19_GOLD", "OS19_SILVER", "OS19_BRONZE"][slot]
		medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		medal.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
		var tones: Array[Color] = [DesignTokens.REWARD, Color("#C0C7D6"), Color("#D08A4A")]
		medal.add_theme_color_override("font_color", tones[slot])
		column.add_child(medal)
		ProgressionWidgets.avatar(column, str(entries[slot].get("avatar_id", "avatar_default")))
		ProgressionWidgets.text(column, _display(entries[slot].get("display_name")), DesignTokens.BODY)
		ProgressionWidgets.text(column, str(entries[slot].get("score", 0)), DesignTokens.METRIC, DesignTokens.PRIMARY)


func _row(parent: Container, entry: Dictionary, highlight: bool) -> void:
	var card := ArcadeCard.new()
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var rank := Label.new()
	rank.text = "#%s" % str(entry.get("rank", ""))
	rank.custom_minimum_size.x = 72
	rank.add_theme_font_size_override("font_size", DesignTokens.BODY)
	rank.add_theme_color_override("font_color", DesignTokens.REWARD if highlight else DesignTokens.TEXT_SECONDARY)
	row.add_child(rank)
	ProgressionWidgets.avatar(row, str(entry.get("avatar_id", "avatar_default")))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	ProgressionWidgets.text(info, _display(entry.get("display_name")), DesignTokens.BODY)
	var meta := Label.new()
	var country: String = str(entry.get("country", ""))
	meta.text = tr("OS19_ROW_META") % [country if not country.is_empty() else "--", int(entry.get("level", 1))]
	meta.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	meta.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	info.add_child(meta)
	var score := Label.new()
	score.text = str(entry.get("score", 0))
	score.add_theme_font_size_override("font_size", DesignTokens.METRIC)
	score.add_theme_color_override("font_color", DesignTokens.PRIMARY)
	row.add_child(score)


func _show_self_card() -> void:
	for child: Node in _footer.get_children():
		child.queue_free()
	var style := StyleBoxFlat.new()
	style.bg_color = DesignTokens.SURFACE_ELEVATED
	style.border_color = DesignTokens.PRIMARY
	style.border_width_top = 2
	style.set_corner_radius_all(20)
	style.set_content_margin_all(12)
	_footer.add_theme_stylebox_override("panel", style)
	_footer.visible = true
	var holder := VBoxContainer.new()
	_footer.add_child(holder)
	ProgressionWidgets.text(holder, "OS19_YOUR_RANK", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	_row(holder, _self_entry, true)


func _empty(key: String) -> void:
	for child: Node in _list.get_children():
		child.queue_free()
	ProgressionWidgets.text(_list, key)


func _sign_in() -> void:
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_reload()


func _display(value: Variant) -> String:
	return value if value is String and not value.is_empty() else tr("OS10_ANONYMOUS")


static func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_LEADERBOARDS_DISABLED"
	return "OS19_REQUEST_FAILED"

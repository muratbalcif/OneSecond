extends SafeScreen

var _body: VBoxContainer
var _status: Label
var _generation: int
var _profile: Dictionary = {}


func _ready() -> void:
	super()
	header("OS20_RANKED_TITLE", SceneRouter.competition)
	_status = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	OnlineService.changed.connect(_refresh_status)
	_refresh_status()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 20)
	scroll.add_child(_body)
	_load()


func _refresh_status() -> void:
	_status.text = OnlineService.status_key()


func _load() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		child.queue_free()
	if not OnlineService.enabled("FEATURE_RANKED_PLAY"):
		ProgressionWidgets.text(_body, "OS19_RANKED_COMING")
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", _sign_in, true)
		return
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/ranked/me")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		ProgressionWidgets.action(_body, "OS19_RETRY", _load, true)
		return
	_profile = reply.data
	_render()


func _render() -> void:
	for child: Node in _body.get_children():
		child.queue_free()
	_league_card()
	_season_strip()
	_stats_row()
	_history()
	ProgressionWidgets.action(_body, "OS20_PLAY_RANKED", _prepare, true)
	ProgressionWidgets.action(_body, "OS19_LEADERBOARDS", SceneRouter.competition_leaderboards)
	if OnlineService.enabled("FEATURE_SEASONS"):
		ProgressionWidgets.action(_body, "OS24_SEASONS_TITLE", SceneRouter.season_dashboard)


func _league_card() -> void:
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	var badge := RankedLeagueBadge.new()
	badge.league_id = str(_profile.get("league", "bronze"))
	badge.custom_minimum_size = Vector2(180, 180)
	column.add_child(badge)
	ProgressionWidgets.text(column, _league_key(str(_profile.get("league", "bronze"))), DesignTokens.TITLE)
	var rp := Label.new()
	rp.text = tr("OS20_RP_VALUE") % int(_profile.get("rating_points", 0))
	rp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rp.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	rp.add_theme_color_override("font_color", DesignTokens.REWARD)
	column.add_child(rp)
	var earned: int = int(_profile.get("progress_earned", 0))
	var required: int = int(_profile.get("progress_required", 1))
	ProgressionWidgets.meter(column, earned, required)
	var next_league: Variant = _profile.get("next_league")
	if next_league is String and not next_league.is_empty():
		var remain: int = maxi(0, int(_profile.get("next_league_min_rp", 0)) - int(_profile.get("rating_points", 0)))
		ProgressionWidgets.text(column, tr("OS20_NEXT_LEAGUE") % [tr(_league_key(next_league)), remain],
			DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	else:
		ProgressionWidgets.text(column, "OS20_MAX_LEAGUE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _season_strip() -> void:
	if not OnlineService.enabled("FEATURE_SEASONS"):
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/seasons/current")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		return
	var season: Dictionary = reply.data.get("season", {}) if reply.data.get("season") is Dictionary else {}
	if season.is_empty():
		return
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	ProgressionWidgets.text(column, "OS24_ACTIVE_SEASON", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(column, str(season.get("title_key", "")), DesignTokens.BODY)
	var remaining: Variant = season.get("remaining_ms")
	if remaining is int and int(remaining) > 0:
		var hours: int = int(remaining) / 3_600_000
		var days: int = hours / 24
		hours = hours % 24
		ProgressionWidgets.text(column, tr("OS24_REMAINING_DAYS") % [days, hours],
			DesignTokens.CAPTION, DesignTokens.PRIMARY)


func _stats_row() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	_stat_tile(row, tr("OS20_STAT_GAMES") % int(_profile.get("total_matches", 0)))
	var accuracy: float = float(_profile.get("average_accuracy", 0.0)) * 100.0
	_stat_tile(row, tr("OS20_STAT_ACCURACY") % int(round(accuracy)))
	var reaction: Variant = _profile.get("average_reaction_ms")
	_stat_tile(row, tr("OS20_STAT_REACTION") % (int(reaction) if reaction != null else 0))


func _stat_tile(parent: Container, text: String) -> void:
	var card := ArcadeCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", DesignTokens.BODY)
	card.add_child(label)


func _history() -> void:
	ProgressionWidgets.text(_body, "OS20_RECENT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/ranked/history")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("items") is Array:
		ProgressionWidgets.text(_body, "OS20_NO_HISTORY", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		return
	var items: Array = reply.data["items"]
	if items.is_empty():
		ProgressionWidgets.text(_body, "OS20_NO_HISTORY", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		return
	for index: int in mini(items.size(), 5):
		if items[index] is Dictionary:
			_history_row(items[index])


func _history_row(item: Dictionary) -> void:
	var card := ArcadeCard.new()
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var delta: int = int(item.get("rating_delta", 0))
	var arrow := Label.new()
	arrow.text = "▲" if delta >= 0 else "▼"
	arrow.add_theme_color_override("font_color", DesignTokens.PRIMARY if delta >= 0 else DesignTokens.ERROR)
	arrow.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	row.add_child(arrow)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var correct: int = int(item.get("correct_answers", 0))
	ProgressionWidgets.text(info, tr("OS20_HISTORY_SCORE") % [correct, 10], DesignTokens.BODY)
	var delta_label := Label.new()
	delta_label.text = ("+%d RP" if delta >= 0 else "%d RP") % delta
	delta_label.add_theme_color_override("font_color", DesignTokens.PRIMARY if delta >= 0 else DesignTokens.ERROR)
	delta_label.add_theme_font_size_override("font_size", DesignTokens.BODY)
	row.add_child(delta_label)


func _prepare() -> void:
	for child: Node in _body.get_children():
		child.queue_free()
	ProgressionWidgets.text(_body, "OS20_MATCH_PREP", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, tr("OS20_MATCH_RULES") % 10, DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(_body, OnlineService.status_key(), DesignTokens.CAPTION, DesignTokens.ACCENT)
	ProgressionWidgets.action(_body, "OS20_START_MATCH", _start_ticket, true)
	ProgressionWidgets.action(_body, "ACTION_MENU", _load)


func _start_ticket() -> void:
	var generation: int = _generation
	ProgressionWidgets.text(_body, "OS20_TICKET_REQUEST")
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/competitive-runs/start", HTTPClient.METHOD_POST, {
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
		_status.text = _error_key(reply.code)
		ProgressionWidgets.action(_body, "OS19_RETRY", _prepare, true)
		return
	if not SceneRouter.ranked(reply.data):
		_status.text = "OS10_TICKET_INVALID"


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_load()


static func _league_key(id: String) -> String:
	return "OS20_LEAGUE_%s" % id.to_upper()


static func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_RANKED_COMING"
	return "OS19_REQUEST_FAILED"

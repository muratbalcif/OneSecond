extends SafeScreen

static var _seen_seasons: Dictionary = {}

var _body: VBoxContainer
var _status: Label
var _generation: int
var _season: Dictionary = {}
var _me: Dictionary = {}
var _tab: String = "overview"
var _rewards: Array = []


func _ready() -> void:
	super()
	header("OS24_SEASONS_TITLE", SceneRouter.competition)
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
	_body.add_theme_constant_override("separation", 16)
	scroll.add_child(_body)
	_load()


func _refresh_status() -> void:
	_status.text = OnlineService.status_key()


func _load() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		child.queue_free()
	if not OnlineService.enabled("FEATURE_SEASONS"):
		ProgressionWidgets.text(_body, "OS24_COMING_SOON")
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", _sign_in, true)
		return
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var generation: int = _generation
	var current: OnlineHttp.Reply = await OnlineService.call_api("/seasons/current")
	if generation != _generation:
		return
	if not current.ok() or not current.data is Dictionary:
		loading.queue_free()
		ProgressionWidgets.text(_body, _error_key(current.code))
		ProgressionWidgets.action(_body, "OS19_RETRY", _load, true)
		return
	_season = current.data.get("season", {}) if current.data.get("season") is Dictionary else {}
	_rewards = current.data.get("rewards", []) if current.data.get("rewards") is Array else []
	if _season.is_empty():
		loading.queue_free()
		_empty_state()
		return
	var me: OnlineHttp.Reply = await OnlineService.call_api("/seasons/%s/me" % str(_season.get("id", "")))
	if generation != _generation:
		return
	loading.queue_free()
	if me.ok() and me.data is Dictionary:
		_me = me.data
	_maybe_announcements()
	_render()


func _empty_state() -> void:
	ProgressionWidgets.text(_body, "OS24_NO_ACTIVE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, "OS24_NO_ACTIVE_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.action(_body, "OS24_HISTORY", _show_history)
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		ProgressionWidgets.action(_body, "OS20_PLAY_RANKED", SceneRouter.ranked_dashboard, true)


func _render() -> void:
	for child: Node in _body.get_children():
		child.queue_free()
	_tabs()
	match _tab:
		"rewards":
			_rewards_section()
		"leaderboard":
			_leaderboard_section()
		"history":
			_history_section()
		_:
			_overview()


func _tabs() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	for entry: Array in [["overview", "OS24_TAB_OVERVIEW"], ["leaderboard", "OS24_TAB_BOARD"],
			["rewards", "OS24_TAB_REWARDS"], ["history", "OS24_TAB_HISTORY"]]:
		var button := Button.new()
		button.text = tr(str(entry[1]))
		button.toggle_mode = true
		button.button_pressed = _tab == str(entry[0])
		button.pressed.connect(_set_tab.bind(str(entry[0])))
		row.add_child(button)


func _set_tab(tab: String) -> void:
	_tab = tab
	_render()


func _overview() -> void:
	var status: String = str(_season.get("status", ""))
	if status == "FINALIZING":
		ProgressionWidgets.text(_body, "OS24_FINALIZING", DesignTokens.BODY, DesignTokens.ACCENT)
	_hero()
	_league_card()
	_ranks_row()
	ProgressionWidgets.action(_body, "OS24_VIEW_REWARDS", _set_tab.bind("rewards"))
	ProgressionWidgets.action(_body, "OS20_PLAY_RANKED", SceneRouter.ranked_dashboard, true)
	ProgressionWidgets.action(_body, "OS24_HISTORY", _set_tab.bind("history"))


func _hero() -> void:
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	ProgressionWidgets.text(column, tr("OS24_SEASON_NUMBER") % int(_season.get("season_number", 1)),
		DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(column, str(_season.get("title_key", "OS24_SEASON_TITLE_01")), DesignTokens.TITLE)
	var remaining: Variant = _season.get("remaining_ms")
	if remaining is int and int(remaining) > 0 and str(_season.get("status", "")) == "ACTIVE":
		ProgressionWidgets.text(column, _format_remaining(int(remaining)), DesignTokens.BODY, DesignTokens.PRIMARY)
	elif str(_season.get("status", "")) == "SCHEDULED":
		ProgressionWidgets.text(column, "OS24_SCHEDULED", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _league_card() -> void:
	var rating: Dictionary = _me.get("rating", {}) if _me.get("rating") is Dictionary else {}
	if rating.is_empty():
		return
	var card := ArcadeCard.new()
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.league_id = str(rating.get("current_league", "bronze"))
	badge.custom_minimum_size = Vector2(96, 96)
	row.add_child(badge)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	ProgressionWidgets.text(info, "OS24_YOUR_LEAGUE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(info, "OS20_LEAGUE_%s" % str(rating.get("current_league", "bronze")).to_upper(),
		DesignTokens.HEADING)
	ProgressionWidgets.text(info, tr("OS20_RP_VALUE") % int(rating.get("current_rating", 0)),
		DesignTokens.BODY, DesignTokens.REWARD)
	ProgressionWidgets.meter(info, int(rating.get("progress_earned", 0)), int(rating.get("progress_required", 1)))
	var next_league: Variant = rating.get("next_league")
	if next_league is String and not next_league.is_empty():
		var remain: int = maxi(0, int(rating.get("next_league_min_rp", 0)) - int(rating.get("current_rating", 0)))
		ProgressionWidgets.text(info, tr("OS20_NEXT_LEAGUE") % [
			tr("OS20_LEAGUE_%s" % str(next_league).to_upper()), remain,
		], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(info, tr("OS24_HIGHEST") % [
		tr("OS20_LEAGUE_%s" % str(rating.get("highest_league", "bronze")).to_upper()),
		int(rating.get("highest_rating", 0)),
	], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _ranks_row() -> void:
	var ranks: Dictionary = _me.get("ranks", {}) if _me.get("ranks") is Dictionary else {}
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	_rank_tile(row, "OS24_RANK_GLOBAL", ranks.get("global"))
	_rank_tile(row, "OS24_RANK_COUNTRY", ranks.get("country"))
	_rank_tile(row, "OS24_RANK_FRIENDS", ranks.get("friends"))


func _rank_tile(parent: HBoxContainer, key: String, value: Variant) -> void:
	var card := ArcadeCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(column)
	ProgressionWidgets.text(column, key, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var text := "—" if value == null else "#%d" % int(value)
	ProgressionWidgets.text(column, text, DesignTokens.HEADING)


func _rewards_section() -> void:
	ProgressionWidgets.text(_body, "OS24_REWARDS_TITLE", DesignTokens.HEADING)
	ProgressionWidgets.text(_body, tr("OS24_MIN_MATCHES") % 10, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var rating: Dictionary = _me.get("rating", {}) if _me.get("rating") is Dictionary else {}
	var current_league: String = str(rating.get("current_league", "bronze"))
	var eligible: bool = bool(rating.get("eligible", false))
	for entry: Variant in _rewards:
		if not entry is Dictionary:
			continue
		var league: String = str(entry.get("league", "bronze"))
		var card := ArcadeCard.new()
		_body.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		var badge := RankedLeagueBadge.new()
		badge.league_id = league
		badge.custom_minimum_size = Vector2(64, 64)
		row.add_child(badge)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		ProgressionWidgets.text(info, "OS20_LEAGUE_%s" % league.to_upper(), DesignTokens.BODY)
		ProgressionWidgets.text(info, tr("OS24_REWARD_SC") % int(entry.get("sc", 0)), DesignTokens.CAPTION)
		var cosmetics: Array = entry.get("cosmetics", []) if entry.get("cosmetics") is Array else []
		if not cosmetics.is_empty():
			ProgressionWidgets.text(info, ", ".join(cosmetics), DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		var unlocked: bool = eligible and _league_at_least(current_league, league)
		ProgressionWidgets.text(row, "OS24_UNLOCKED" if unlocked else "OS24_LOCKED",
			DesignTokens.CAPTION, DesignTokens.PRIMARY if unlocked else DesignTokens.TEXT_SECONDARY)
	var reward: Dictionary = _me.get("reward", {}) if _me.get("reward") is Dictionary else {}
	if str(reward.get("status", "")) == "GRANTED":
		ProgressionWidgets.action(_body, "OS24_COLLECT", _acknowledge, true)
	ProgressionWidgets.text(_body, "OS24_REWARDS_FOOTER", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _leaderboard_section() -> void:
	ProgressionWidgets.text(_body, "OS24_TAB_BOARD", DesignTokens.HEADING)
	var scopes := HBoxContainer.new()
	scopes.add_theme_constant_override("separation", 8)
	_body.add_child(scopes)
	for scope: String in ["global", "country", "friends"]:
		var button := Button.new()
		button.text = tr("OS24_SCOPE_%s" % scope.to_upper())
		button.pressed.connect(_load_board.bind(scope))
		scopes.add_child(button)
	_load_board("global")


func _load_board(scope: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/seasons/%s/leaderboard?scope=%s" % [str(_season.get("id", "")), scope])
	if generation != _generation:
		return
	# Keep tabs/header; rebuild list after scope buttons (children after index 1).
	while _body.get_child_count() > 3:
		var last: Node = _body.get_child(_body.get_child_count() - 1)
		_body.remove_child(last)
		last.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var entries: Array = reply.data.get("entries", []) if reply.data.get("entries") is Array else []
	if entries.is_empty():
		ProgressionWidgets.text(_body, "OS24_BOARD_EMPTY")
		return
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_body.add_child(row)
		ProgressionWidgets.text(row, "#%d" % int(entry.get("rank", 0)), DesignTokens.BODY)
		var badge := RankedLeagueBadge.new()
		badge.league_id = str(entry.get("league", "bronze"))
		badge.custom_minimum_size = Vector2(40, 40)
		row.add_child(badge)
		var name_text: String = str(entry.get("display_name", entry.get("public_code", "")))
		ProgressionWidgets.text(row, name_text, DesignTokens.BODY)
		ProgressionWidgets.text(row, tr("OS20_RP_VALUE") % int(entry.get("rating_points", entry.get("score", 0))),
			DesignTokens.CAPTION, DesignTokens.REWARD)


func _history_section() -> void:
	ProgressionWidgets.text(_body, "OS24_HISTORY", DesignTokens.HEADING)
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/seasons/me/history")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var items: Array = reply.data.get("items", []) if reply.data.get("items") is Array else []
	if items.is_empty():
		ProgressionWidgets.text(_body, "OS24_HISTORY_EMPTY")
		return
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var season: Dictionary = item.get("season", {}) if item.get("season") is Dictionary else {}
		var card := ArcadeCard.new()
		_body.add_child(card)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
		card.add_child(column)
		ProgressionWidgets.text(column, str(season.get("title_key", "")), DesignTokens.BODY)
		ProgressionWidgets.text(column, tr("OS24_HISTORY_LINE") % [
			tr("OS20_LEAGUE_%s" % str(item.get("final_league", "bronze")).to_upper()),
			int(item.get("final_rating", 0)),
			int(item.get("global_rank", 0)),
		], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _show_history() -> void:
	_set_tab("history")


func _acknowledge() -> void:
	var id: String = str(_season.get("id", ""))
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/seasons/%s/rewards/acknowledge" % id, HTTPClient.METHOD_POST, {})
	if reply.ok():
		_status.text = "OS24_REWARD_COLLECTED"
		_load()
	else:
		_status.text = _error_key(reply.code)


func _maybe_announcements() -> void:
	var id: String = str(_season.get("id", ""))
	if id.is_empty():
		return
	var status: String = str(_season.get("status", ""))
	if status == "ACTIVE" and not bool(_seen_seasons.get(id, false)):
		_status.text = "OS24_SEASON_STARTED"
		_seen_seasons[id] = true
	var reward: Dictionary = _me.get("reward", {}) if _me.get("reward") is Dictionary else {}
	if str(reward.get("status", "")) == "GRANTED" and not bool(_seen_seasons.get("%s_reward" % id, false)):
		_status.text = "OS24_REWARD_READY"
		_seen_seasons["%s_reward" % id] = true


func _format_remaining(ms: int) -> String:
	var hours: int = ms / 3_600_000
	var days: int = hours / 24
	hours = hours % 24
	if days > 0:
		return tr("OS24_REMAINING_DAYS") % [days, hours]
	return tr("OS24_REMAINING_HOURS") % hours


func _league_at_least(current: String, target: String) -> bool:
	var order: Array[String] = ["bronze", "silver", "gold", "platinum", "diamond", "master", "legend"]
	return order.find(current) >= order.find(target)


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	SceneRouter.online(&"account")


func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS24_COMING_SOON"
	return "OS19_REQUEST_FAILED"

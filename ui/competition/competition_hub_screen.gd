extends SafeScreen

var _body: VBoxContainer
var _status: Label
var _generation: int


func _ready() -> void:
	super()
	label("OS19_COMPETITION", DesignTokens.TITLE)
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
	_build()


func _refresh_status() -> void:
	_status.text = OnlineService.status_key()


func _build() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if not OnlineService.configured() or not OnlineService.enabled("FEATURE_ONLINE_AUTH"):
		_state_card("OS19_ONLINE_UNAVAILABLE", "OS10_REFRESH", _reconnect)
		_local_challenges_link()
		return
	_season_card()
	_ranked_button()
	_module_grid()
	_local_challenges_link()


func _season_card() -> void:
	if OnlineService.enabled("FEATURE_SEASONS") and not OnlineService.player.is_empty():
		_season_summary_card()
		return
	if OnlineService.enabled("FEATURE_RANKED_PLAY") and not OnlineService.player.is_empty():
		_ranked_summary_card()
		return
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	ProgressionWidgets.text(column, "OS24_SEASONS_TITLE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if OnlineService.enabled("FEATURE_SEASONS"):
		ProgressionWidgets.text(column, "OS10_AUTH_REQUIRED", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	elif OnlineService.enabled("FEATURE_RANKED_PLAY"):
		ProgressionWidgets.text(column, "OS20_RANKED_TITLE", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	else:
		ProgressionWidgets.text(column, "OS19_COMING_SOON", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)


func _season_summary_card() -> void:
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	var loading: Label = ProgressionWidgets.text(column, "OS19_LOADING", DesignTokens.CAPTION)
	var generation: int = _generation
	var current: OnlineHttp.Reply = await OnlineService.call_api("/seasons/current")
	if generation != _generation or not is_instance_valid(column):
		return
	loading.queue_free()
	if not current.ok() or not current.data is Dictionary:
		ProgressionWidgets.text(column, "OS24_SEASONS_TITLE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		ProgressionWidgets.text(column, _hub_error(current.code), DesignTokens.BODY)
		return
	var season: Dictionary = current.data.get("season", {}) if current.data.get("season") is Dictionary else {}
	if season.is_empty():
		ProgressionWidgets.text(column, "OS24_SEASONS_TITLE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		ProgressionWidgets.text(column, "OS24_NO_ACTIVE", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
		if OnlineService.enabled("FEATURE_RANKED_PLAY"):
			_ranked_summary_into(column)
		return
	ProgressionWidgets.text(column, str(season.get("title_key", "OS24_SEASON_TITLE_01")), DesignTokens.HEADING)
	var remaining: Variant = season.get("remaining_ms")
	if remaining is int and int(remaining) > 0 and str(season.get("status", "")) == "ACTIVE":
		var hours: int = int(remaining) / 3_600_000
		var days: int = hours / 24
		hours = hours % 24
		ProgressionWidgets.text(column, tr("OS24_REMAINING_DAYS") % [days, hours],
			DesignTokens.CAPTION, DesignTokens.PRIMARY)
	elif str(season.get("status", "")) == "FINALIZING":
		ProgressionWidgets.text(column, "OS24_FINALIZING", DesignTokens.CAPTION, DesignTokens.ACCENT)
	var me: OnlineHttp.Reply = await OnlineService.call_api("/seasons/%s/me" % str(season.get("id", "")))
	if generation != _generation or not is_instance_valid(column):
		return
	if me.ok() and me.data is Dictionary:
		var rating: Dictionary = me.data.get("rating", {}) if me.data.get("rating") is Dictionary else {}
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		column.add_child(row)
		var badge := RankedLeagueBadge.new()
		badge.league_id = str(rating.get("current_league", "bronze"))
		badge.custom_minimum_size = Vector2(96, 96)
		row.add_child(badge)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		ProgressionWidgets.text(info, "OS20_LEAGUE_%s" % str(rating.get("current_league", "bronze")).to_upper(),
			DesignTokens.BODY)
		ProgressionWidgets.text(info, tr("OS20_RP_VALUE") % int(rating.get("current_rating", 0)),
			DesignTokens.BODY, DesignTokens.REWARD)
		ProgressionWidgets.meter(column, int(rating.get("progress_earned", 0)), int(rating.get("progress_required", 1)))
	var open := Button.new()
	open.flat = true
	open.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	open.pressed.connect(SceneRouter.season_dashboard)
	card.add_child(open)


func _ranked_summary_into(column: VBoxContainer) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/ranked/me")
	if generation != _generation or not is_instance_valid(column):
		return
	if not reply.ok() or not reply.data is Dictionary:
		return
	var profile: Dictionary = reply.data
	ProgressionWidgets.text(column, "OS20_LEAGUE_%s" % str(profile.get("league", "bronze")).to_upper(),
		DesignTokens.BODY)
	ProgressionWidgets.text(column, tr("OS20_RP_VALUE") % int(profile.get("rating_points", 0)),
		DesignTokens.CAPTION, DesignTokens.REWARD)


func _ranked_summary_card() -> void:
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	var loading: Label = ProgressionWidgets.text(column, "OS19_LOADING", DesignTokens.CAPTION)
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/ranked/me")
	if generation != _generation or not is_instance_valid(column):
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(column, "OS20_RANKED_TITLE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		ProgressionWidgets.text(column, _hub_error(reply.code), DesignTokens.BODY)
		return
	var profile: Dictionary = reply.data
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	var badge := RankedLeagueBadge.new()
	badge.league_id = str(profile.get("league", "bronze"))
	badge.custom_minimum_size = Vector2(96, 96)
	row.add_child(badge)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	ProgressionWidgets.text(info, "OS20_LEAGUE_%s" % str(profile.get("league", "bronze")).to_upper(), DesignTokens.HEADING)
	ProgressionWidgets.text(info, tr("OS20_RP_VALUE") % int(profile.get("rating_points", 0)), DesignTokens.BODY, DesignTokens.REWARD)
	ProgressionWidgets.meter(column, int(profile.get("progress_earned", 0)), int(profile.get("progress_required", 1)))
	var next_league: Variant = profile.get("next_league")
	if next_league is String and not next_league.is_empty():
		var remain: int = maxi(0, int(profile.get("next_league_min_rp", 0)) - int(profile.get("rating_points", 0)))
		ProgressionWidgets.text(column, tr("OS20_NEXT_LEAGUE") % [
			tr("OS20_LEAGUE_%s" % str(next_league).to_upper()), remain,
		], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var open := Button.new()
	open.flat = true
	open.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	open.pressed.connect(_open_ranked)
	card.add_child(open)


func _ranked_button() -> void:
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		ProgressionWidgets.action(_body, "OS19_PLAY_RANKED", _open_ranked, true)
		ProgressionWidgets.action(_body, "OS19_LEADERBOARDS", _open_leaderboards)
	else:
		var pending: Button = ProgressionWidgets.action(_body, "OS19_PLAY_RANKED", _coming_soon.bind("OS19_RANKED_COMING"), true)
		pending.modulate = Color(1, 1, 1, 0.55)


func _module_grid() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	_body.add_child(grid)
	_module(grid, "OS19_LEADERBOARDS", "OS19_LEADERBOARDS_DESC", &"trophy",
		OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"), _open_leaderboards, "OS19_LEADERBOARDS_DISABLED")
	_friends_module(grid)
	_duels_module(grid)
	_module(grid, "OS19_DAILY", "OS19_DAILY_DESC", &"timer",
		OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"), _open_daily, "OS19_DAILY_COMING")


func _module(parent: GridContainer, title: String, detail: String, icon: StringName,
		enabled: bool, action: Callable, coming_key: String) -> void:
	var card := ArcadeCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 220)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var art := TextureRect.new()
	art.texture = ArcadeIcons.texture(icon)
	art.custom_minimum_size = Vector2(56, 56)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.modulate = DesignTokens.PRIMARY if enabled else DesignTokens.TEXT_SECONDARY
	column.add_child(art)
	ProgressionWidgets.text(column, title, DesignTokens.BODY)
	ProgressionWidgets.text(column, detail if enabled else "OS19_COMING_SOON", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var button := Button.new()
	button.flat = true
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(action if enabled else _coming_soon.bind(coming_key))
	card.add_child(button)
	if not enabled:
		card.modulate = Color(1, 1, 1, 0.7)


func _local_challenges_link() -> void:
	ProgressionWidgets.action(_body, "OS19_LOCAL_CHALLENGES", SceneRouter.progression.bind(&"dashboard"))


func _open_leaderboards() -> void:
	SceneRouter.competition_leaderboards()


func _friends_module(grid: GridContainer) -> void:
	var enabled: bool = OnlineService.enabled("FEATURE_FRIENDS")
	var card := ArcadeCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 220)
	grid.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var art := TextureRect.new()
	art.texture = ArcadeIcons.texture(&"profile")
	art.custom_minimum_size = Vector2(56, 56)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.modulate = DesignTokens.PRIMARY if enabled else DesignTokens.TEXT_SECONDARY
	column.add_child(art)
	ProgressionWidgets.text(column, "OS19_FRIENDS", DesignTokens.BODY)
	var detail: Label = ProgressionWidgets.text(column,
		"OS19_FRIENDS_DESC" if enabled else "OS19_COMING_SOON", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var button := Button.new()
	button.flat = true
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(_open_friends if enabled else _coming_soon.bind("OS19_FRIENDS_COMING"))
	card.add_child(button)
	if not enabled:
		card.modulate = Color(1, 1, 1, 0.7)
		return
	if OnlineService.player.is_empty():
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/summary")
	if generation != _generation or not is_instance_valid(detail):
		return
	if reply.ok() and reply.data is Dictionary:
		var friends: int = int(reply.data.get("friend_count", 0))
		var pending: int = int(reply.data.get("pending_incoming", 0))
		detail.text = tr("OS22_HUB_FRIENDS") % [friends, pending]


func _open_friends() -> void:
	SceneRouter.friends_dashboard()


func _duels_module(grid: GridContainer) -> void:
	var enabled: bool = OnlineService.enabled("FEATURE_DUELS")
	var card := ArcadeCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 220)
	grid.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var art := TextureRect.new()
	art.texture = ArcadeIcons.texture(&"play")
	art.custom_minimum_size = Vector2(56, 56)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.modulate = DesignTokens.PRIMARY if enabled else DesignTokens.TEXT_SECONDARY
	column.add_child(art)
	ProgressionWidgets.text(column, "OS19_DUELS", DesignTokens.BODY)
	var detail: Label = ProgressionWidgets.text(column,
		"OS19_DUELS_DESC" if enabled else "OS19_COMING_SOON", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var button := Button.new()
	button.flat = true
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(_open_duels if enabled else _coming_soon.bind("OS19_DUELS_COMING"))
	card.add_child(button)
	if not enabled:
		card.modulate = Color(1, 1, 1, 0.7)
		return
	if OnlineService.player.is_empty():
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/summary")
	if generation != _generation or not is_instance_valid(detail):
		return
	if reply.ok() and reply.data is Dictionary:
		detail.text = tr("OS23_HUB_BADGE") % [
			int(reply.data.get("pending_invitations", 0)),
			int(reply.data.get("active_duels", 0)),
		]


func _open_duels() -> void:
	SceneRouter.duels_dashboard()


func _open_daily() -> void:
	SceneRouter.daily_dashboard()


func _open_ranked() -> void:
	SceneRouter.ranked_dashboard()


func _hub_error(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_RANKED_COMING"
	return "OS19_REQUEST_FAILED"


func _coming_soon(key: String) -> void:
	_status.text = key


func _reconnect() -> void:
	var generation: int = _generation
	await OnlineService.discover()
	if generation == _generation:
		_build()


func _state_card(message: String, action_key: String, action: Callable) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.text(card, message)
	ProgressionWidgets.action(card, action_key, action, true)

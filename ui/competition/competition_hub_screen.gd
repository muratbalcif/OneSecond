extends SafeScreen

var _body: VBoxContainer
var _status_pill: PanelContainer
var _status_label: Label
var _seasons_hero_card: Control
var _generation: int


func _ready() -> void:
	super()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	content.add_child(header)
	var title_row := HBoxContainer.new()
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_theme_constant_override("separation", 14)
	header.add_child(title_row)
	var trophy := TextureRect.new()
	trophy.texture = ArcadeIcons.texture(&"trophy")
	trophy.custom_minimum_size = Vector2(56, 56)
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trophy.modulate = DesignTokens.PRIMARY
	title_row.add_child(trophy)
	var title := Label.new()
	title.text = "OS19_COMPETITION"
	title.add_theme_font_override("font", HubWidgets.bold_font(title))
	title.add_theme_font_size_override("font_size", DesignTokens.TITLE - 6)
	title_row.add_child(title)
	_status_pill = HubWidgets.status_pill(header, OnlineService.status_key())
	_status_label = _status_pill.get_child(0).get_child(1) as Label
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
	if _status_label != null:
		_status_label.text = OnlineService.status_key()


func _build() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if OnlineService.configured() and OnlineService.enabled("FEATURE_ONLINE_AUTH") \
			and OnlineService.player.is_empty():
		HubWidgets.sign_in_banner(_body, _sign_in)
	elif not OnlineService.configured() or not OnlineService.enabled("FEATURE_ONLINE_AUTH"):
		_state_card("OS19_ONLINE_UNAVAILABLE", "OS10_REFRESH", _reconnect)
	_seasons_hero()
	_ranked_cta()
	_module_grid()
	HubWidgets.footer_link(_body, "OS19_LOCAL_CHALLENGES",
		load("res://assets/missions/calendar.svg") as Texture2D,
		SceneRouter.progression.bind(&"dashboard"))


func _seasons_hero() -> void:
	var action: Callable = _open_seasons
	if not OnlineService.enabled("FEATURE_SEASONS"):
		action = _coming_soon.bind("OS19_SEASON_COMING")
	elif OnlineService.player.is_empty():
		action = _sign_in
	_seasons_hero_card = HubWidgets.gradient_hero(_body, "OS24_SEASONS_TITLE", "OS19_SEASONS_DESC",
		load("res://assets/missions/trophy.svg") as Texture2D, action)
	# Keep live summary available for signed-in seasons (and OS-24 hub contract).
	if OnlineService.enabled("FEATURE_SEASONS") and not OnlineService.player.is_empty():
		_season_summary_card()


func _season_summary_card() -> void:
	var generation: int = _generation
	var current: OnlineHttp.Reply = await OnlineService.call_api("/seasons/current")
	if generation != _generation or not is_instance_valid(_body):
		return
	if not current.ok() or not current.data is Dictionary:
		return
	var season: Dictionary = current.data.get("season", {}) if current.data.get("season") is Dictionary else {}
	if season.is_empty():
		return
	var card := ArcadeCard.new()
	card.set_accent(Color("#8B6CFF"))
	_body.add_child(card)
	if is_instance_valid(_seasons_hero_card):
		_body.move_child(card, _seasons_hero_card.get_index() + 1)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	ProgressionWidgets.text(column, str(season.get("title_key", "OS24_SEASON_TITLE_01")), DesignTokens.HEADING)
	var remaining: Variant = season.get("remaining_ms")
	if remaining is int and int(remaining) > 0 and str(season.get("status", "")) == "ACTIVE":
		var hours: int = int(remaining) / 3_600_000
		var days: int = hours / 24
		hours = hours % 24
		ProgressionWidgets.text(column, tr("OS24_REMAINING_DAYS") % [days, hours],
			DesignTokens.CAPTION, DesignTokens.PRIMARY)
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
	HubWidgets.hit_button(card, "OS24_SEASONS_TITLE", SceneRouter.season_dashboard)


func _ranked_cta() -> void:
	var action: Callable = _open_ranked
	if not OnlineService.enabled("FEATURE_RANKED_PLAY"):
		action = _coming_soon.bind("OS19_RANKED_COMING")
	elif OnlineService.player.is_empty():
		action = _sign_in
	HubWidgets.hero_cta(_body, "OS19_PLAY_RANKED", "OS19_PLAY_RANKED_DESC",
		load("res://assets/modes/crown.svg") as Texture2D, Color("#5BEBB0"), Color("#0B1F1A"), action)


func _module_grid() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	_body.add_child(grid)
	_module(grid, "OS19_LEADERBOARDS", "OS19_LEADERBOARDS_DESC", ArcadeIcons.texture(&"trophy"),
		Color("#69F2C0"), OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"),
		_open_leaderboards, "OS19_LEADERBOARDS_DISABLED")
	_friends_module(grid)
	_duels_module(grid)
	_module(grid, "OS19_DAILY", "OS19_DAILY_DESC", load("res://assets/missions/calendar.svg") as Texture2D,
		Color("#A98BFF"), OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"),
		_open_daily, "OS19_DAILY_COMING")


func _module(parent: GridContainer, title: String, detail: String, art: Texture2D, tone: Color,
		enabled: bool, action: Callable, coming_key: String) -> void:
	var run: Callable = action if enabled else _coming_soon.bind(coming_key)
	if enabled and OnlineService.player.is_empty() and title != "OS19_LEADERBOARDS":
		run = _sign_in
	HubWidgets.module_tile(parent, title, detail, art, tone, enabled, run)


func _friends_module(grid: GridContainer) -> void:
	var enabled: bool = OnlineService.enabled("FEATURE_FRIENDS")
	var run: Callable = _open_friends
	if not enabled:
		run = _coming_soon.bind("OS19_FRIENDS_COMING")
	elif OnlineService.player.is_empty():
		run = _sign_in
	var card: PanelContainer = HubWidgets.module_tile(grid, "OS19_FRIENDS", "OS19_FRIENDS_DESC",
		ArcadeIcons.texture(&"profile"), Color("#FF6B86"), enabled, run)
	if not enabled or OnlineService.player.is_empty():
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/summary")
	if generation != _generation or not is_instance_valid(card):
		return
	if reply.ok() and reply.data is Dictionary:
		var detail: Label = _module_body(card)
		if detail != null:
			detail.text = tr("OS22_HUB_FRIENDS") % [
				int(reply.data.get("friend_count", 0)), int(reply.data.get("pending_incoming", 0)),
			]


func _duels_module(grid: GridContainer) -> void:
	var enabled: bool = OnlineService.enabled("FEATURE_DUELS")
	var run: Callable = _open_duels
	if not enabled:
		run = _coming_soon.bind("OS19_DUELS_COMING")
	elif OnlineService.player.is_empty():
		run = _sign_in
	var card: PanelContainer = HubWidgets.module_tile(grid, "OS19_DUELS", "OS19_DUELS_DESC",
		ArcadeIcons.texture(&"play"), Color("#FF8AD8"), enabled, run)
	if not enabled or OnlineService.player.is_empty():
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/summary")
	if generation != _generation or not is_instance_valid(card):
		return
	if reply.ok() and reply.data is Dictionary:
		var detail: Label = _module_body(card)
		if detail != null:
			detail.text = tr("OS23_HUB_BADGE") % [
				int(reply.data.get("pending_invitations", 0)),
				int(reply.data.get("active_duels", 0)),
			]


func _module_body(card: PanelContainer) -> Label:
	var column: Node = card.get_child(0) if card.get_child_count() > 0 else null
	if column == null:
		return null
	for child: Node in column.get_children():
		if child is Label and (child as Label).get_theme_font_size("font_size") <= DesignTokens.CAPTION + 6:
			return child as Label
	return null


func _open_leaderboards() -> void:
	SceneRouter.competition_leaderboards()


func _open_friends() -> void:
	SceneRouter.friends_dashboard()


func _open_duels() -> void:
	SceneRouter.duels_dashboard()


func _open_daily() -> void:
	SceneRouter.daily_dashboard()


func _open_ranked() -> void:
	SceneRouter.ranked_dashboard()


func _open_seasons() -> void:
	SceneRouter.season_dashboard()


func _coming_soon(key: String) -> void:
	if _status_label != null:
		_status_label.text = key


func _sign_in() -> void:
	var generation: int = _generation
	await OnlineService.sign_in()
	if generation == _generation:
		_build()


func _reconnect() -> void:
	var generation: int = _generation
	await OnlineService.discover()
	if generation == _generation:
		_build()


func _state_card(message: String, action_key: String, action: Callable) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.text(card, message)
	ProgressionWidgets.action(card, action_key, action, true)

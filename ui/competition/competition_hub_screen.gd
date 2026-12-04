extends SafeScreen

## Competition Arena hub — season hero, ranked row, 2×2 modules, local tasks.

var _body: VBoxContainer
var _header: ArenaHeader
var _season_card: SeasonHeroCard
var _ranked_card: RankedPlayCard
var _friends_tile: CompetitionModuleTile
var _duels_tile: CompetitionModuleTile
var _generation: int


func _ready() -> void:
	super()
	content.add_theme_constant_override("separation", ArenaDesignTokens.SECTION_SPACING)
	_header = ArenaHeader.new()
	content.add_child(_header)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", ArenaDesignTokens.SECTION_SPACING)
	scroll.add_child(_body)
	if not SettingsService.reduced_motion:
		_body.modulate.a = 0.0
		_body.position.y = 24.0
		var intro := create_tween()
		intro.set_parallel(true)
		intro.tween_property(_body, "modulate:a", 1.0, 0.22)
		intro.tween_property(_body, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_build()


func _build() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_season_card = null
	_ranked_card = null
	_friends_tile = null
	_duels_tile = null
	if OnlineService.configured() and OnlineService.enabled("FEATURE_ONLINE_AUTH") \
			and OnlineService.player.is_empty():
		HubWidgets.sign_in_banner(_body, _sign_in)
	elif not OnlineService.configured() or not OnlineService.enabled("FEATURE_ONLINE_AUTH"):
		_state_card("OS19_ONLINE_UNAVAILABLE", "OS10_REFRESH", _reconnect)
	_mount_season_hero()
	_mount_ranked_card()
	_module_grid()
	_local_tasks_row()


func _mount_season_hero() -> void:
	_season_card = SeasonHeroCard.new()
	_body.add_child(_season_card)
	_season_card.explore_pressed.connect(_on_explore_season)
	if not OnlineService.enabled("FEATURE_SEASONS"):
		_season_card.show_unavailable("OS19_SEASON_COMING")
		return
	if OnlineService.player.is_empty():
		_season_card.show_unavailable("OS10_AUTH_REQUIRED")
		return
	_season_summary_card()


func _season_summary_card() -> void:
	## Kept for OS-24 hub contract; fills the unified SeasonHeroCard in place.
	if _season_card == null:
		return
	_season_card.show_loading()
	var generation: int = _generation
	var current: OnlineHttp.Reply = await OnlineService.call_api("/seasons/current")
	if generation != _generation or not is_instance_valid(_season_card):
		return
	if not current.ok() or not current.data is Dictionary:
		_season_card.show_unavailable(_hub_error(current.code))
		return
	var season: Dictionary = current.data.get("season", {}) if current.data.get("season") is Dictionary else {}
	if season.is_empty():
		_season_card.show_unavailable("OS24_NO_ACTIVE")
		return
	var rating: Dictionary = {}
	var me: OnlineHttp.Reply = await OnlineService.call_api("/seasons/%s/me" % str(season.get("id", "")))
	if generation != _generation or not is_instance_valid(_season_card):
		return
	if me.ok() and me.data is Dictionary and me.data.get("rating") is Dictionary:
		rating = me.data["rating"]
	_season_card.apply_season(season, rating)


func _mount_ranked_card() -> void:
	_ranked_card = RankedPlayCard.new()
	_body.add_child(_ranked_card)
	var enabled: bool = OnlineService.enabled("FEATURE_RANKED_PLAY")
	_ranked_card.configure(enabled, not enabled)
	if enabled:
		_ranked_card.activated.connect(_open_ranked if not OnlineService.player.is_empty() else _sign_in)
	else:
		_ranked_card.activated.connect(_coming_soon.bind("OS19_RANKED_COMING"))


func _module_grid() -> void:
	var grid := GridContainer.new()
	var viewport_w: float = get_viewport().get_visible_rect().size.x
	grid.columns = 2 if viewport_w >= 700.0 else 1
	grid.add_theme_constant_override("h_separation", ArenaDesignTokens.GRID_SPACING)
	grid.add_theme_constant_override("v_separation", ArenaDesignTokens.GRID_SPACING)
	_body.add_child(grid)
	_add_module(grid, "OS19_LEADERBOARDS", "OS19_LEADERBOARDS_DESC", ArcadeIcons.texture(&"trophy"),
		ArenaDesignTokens.ACCENT_LEADERBOARDS, ArenaDesignTokens.ACCENT_LEADERBOARDS_BG,
		OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"), _open_leaderboards, "OS19_LEADERBOARDS_DISABLED")
	_duels_tile = _add_module(grid, "OS19_DUELS", "OS19_DUELS_DESC", ArcadeIcons.texture(&"play"),
		ArenaDesignTokens.ACCENT_DUELS, ArenaDesignTokens.ACCENT_DUELS_BG,
		OnlineService.enabled("FEATURE_DUELS"), _open_duels, "OS19_DUELS_COMING")
	_friends_tile = _add_module(grid, "OS19_FRIENDS", "OS19_FRIENDS_DESC", ArcadeIcons.texture(&"profile"),
		ArenaDesignTokens.ACCENT_FRIENDS, ArenaDesignTokens.ACCENT_FRIENDS_BG,
		OnlineService.enabled("FEATURE_FRIENDS"), _open_friends, "OS19_FRIENDS_COMING")
	_add_module(grid, "OS19_DAILY", "OS19_DAILY_DESC", load("res://assets/missions/calendar.svg") as Texture2D,
		ArenaDesignTokens.ACCENT_DAILY, ArenaDesignTokens.ACCENT_DAILY_BG,
		OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"), _open_daily, "OS19_DAILY_COMING")
	_refresh_friends_badge()
	_refresh_duels_badge()


func _add_module(parent: GridContainer, title: String, detail: String, art: Texture2D, accent: Color,
		icon_bg: Color, enabled: bool, action: Callable, coming_key: String) -> CompetitionModuleTile:
	var tile := CompetitionModuleTile.new()
	parent.add_child(tile)
	tile.configure(title, detail if enabled else "OS19_COMING_SOON", art, accent, icon_bg, true)
	var run: Callable = action if enabled else _coming_soon.bind(coming_key)
	if enabled and OnlineService.player.is_empty() and title != "OS19_LEADERBOARDS":
		run = _sign_in
	tile.pressed.connect(run)
	# Keep pressed affordance even when "coming soon" — CTA still reports status.
	if not enabled:
		tile.set_description("OS19_COMING_SOON")
	return tile


func _local_tasks_row() -> void:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size.y = 120
	row.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SURFACE, ArenaDesignTokens.BORDER, ArenaDesignTokens.RADIUS_LG,
		ArenaDesignTokens.CARD_PADDING))
	_body.add_child(row)
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(inner)
	var icon_wrap := PanelContainer.new()
	icon_wrap.custom_minimum_size = Vector2(64, 64)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.ACCENT_LOCAL_BG, Color(0, 0, 0, 0), ArenaDesignTokens.RADIUS_MD, 10))
	inner.add_child(icon_wrap)
	var icon := TextureRect.new()
	icon.texture = ArcadeIcons.texture(&"challenges")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ArenaDesignTokens.ICON_SM, ArenaDesignTokens.ICON_SM)
	icon.modulate = ArenaDesignTokens.ACCENT_LOCAL
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon)
	var title := Label.new()
	title.text = "ARENA_LOCAL_TASKS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_theme_font_override("font", ArenaDesignTokens.bold(title))
	title.add_theme_font_size_override("font_size", ArenaDesignTokens.CARD_TITLE)
	title.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(title)
	var chevron := TextureRect.new()
	chevron.texture = ArcadeIcons.texture(&"back")
	chevron.flip_h = true
	chevron.custom_minimum_size = Vector2(32, 32)
	chevron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chevron.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chevron.modulate = ArenaDesignTokens.TEXT_TERTIARY
	chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(chevron)
	HubWidgets.hit_button(row, "ARENA_LOCAL_TASKS", SceneRouter.progression.bind(&"dashboard"))


func _refresh_friends_badge() -> void:
	if _friends_tile == null or not OnlineService.enabled("FEATURE_FRIENDS") or OnlineService.player.is_empty():
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/summary")
	if generation != _generation or not is_instance_valid(_friends_tile):
		return
	if reply.ok() and reply.data is Dictionary:
		_friends_tile.set_description(tr("OS22_HUB_FRIENDS") % [
			int(reply.data.get("friend_count", 0)), int(reply.data.get("pending_incoming", 0)),
		])
		_friends_tile.set_badge_count(int(reply.data.get("pending_incoming", 0)))


func _refresh_duels_badge() -> void:
	if _duels_tile == null or not OnlineService.enabled("FEATURE_DUELS") or OnlineService.player.is_empty():
		return
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/summary")
	if generation != _generation or not is_instance_valid(_duels_tile):
		return
	if reply.ok() and reply.data is Dictionary:
		_duels_tile.set_description(tr("OS23_HUB_BADGE") % [
			int(reply.data.get("pending_invitations", 0)),
			int(reply.data.get("active_duels", 0)),
		])
		_duels_tile.set_badge_count(int(reply.data.get("pending_invitations", 0)))


func _on_explore_season() -> void:
	if not OnlineService.enabled("FEATURE_SEASONS"):
		_coming_soon("OS19_SEASON_COMING")
	elif OnlineService.player.is_empty():
		_sign_in()
	else:
		_open_seasons()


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
	if _header != null:
		_header.set_status_message(key)


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	await OnlineService.sign_in()
	if generation == _generation:
		_build()


func _reconnect() -> void:
	var generation: int = _generation
	await OnlineService.discover()
	if generation == _generation:
		_build()


func _hub_error(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_SEASON_COMING"
	return "OS19_REQUEST_FAILED"


func _state_card(message: String, action_key: String, action: Callable) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.text(card, message)
	ProgressionWidgets.action(card, action_key, action, true)


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(
			Color("#090A11") if SettingsService.high_contrast else ArenaDesignTokens.BACKGROUND)

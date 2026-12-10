extends SafeScreen

## Competition Arena hub (OS-30): header, season hero, Play Ranked, 2×2 modules, Local Tasks.

const MAX_CONTENT_WIDTH: float = 1180.0
const GLOW_ROOM: float = 5.0

var _body: VBoxContainer
var _backdrop: PremiumBackdrop
var _header: ArenaHeader
var _season_card: SeasonHeroCard
var _ranked_card: RankedPlayCard
var _friends_tile: CompetitionModuleTile
var _duels_tile: CompetitionModuleTile
var _generation: int
var _scroll: ScrollContainer


func _ready() -> void:
	super()
	_backdrop = PremiumBackdrop.new(&"arena")
	add_child(_backdrop)
	move_child(_backdrop, _background.get_index() + 1)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", ArenaPremiumTheme.px(6))
	_header = ArenaHeader.new()
	content.add_child(_header)
	var scroll := ScrollContainer.new()
	scroll.name = "ArenaScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	var pad := MarginContainer.new()
	pad.name = "GlowRoom"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.name = "ArenaBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", ArenaPremiumTheme.px(ArenaPremiumTheme.GAP))
	pad.add_child(_body)
	_scroll = scroll
	scroll.resized.connect(_fit_width.bind(scroll, pad))
	scroll.resized.connect(_fit_height)
	if not SettingsService.reduced_motion:
		_body.modulate.a = 0.0
		var intro := create_tween()
		intro.tween_property(_body, "modulate:a", 1.0, 0.2)
	_build()


## Tablets: keep the phone composition centered instead of stretching cards.
## The inner margin also leaves room for the cards' outer glow inside the scroll clip.
func _fit_width(scroll: ScrollContainer, pad: MarginContainer) -> void:
	var side: int = ArenaPremiumTheme.px(GLOW_ROOM) + int(maxf(0.0, scroll.size.x - MAX_CONTENT_WIDTH) * 0.5)
	pad.add_theme_constant_override("margin_left", side)
	pad.add_theme_constant_override("margin_right", side)
	pad.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(GLOW_ROOM))
	pad.add_theme_constant_override("margin_bottom", ArenaPremiumTheme.px(GLOW_ROOM))


## Screen edge padding: the scroll's inner glow room makes up the rest of PAD_H.
func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	var edge: int = ArenaPremiumTheme.px(ArenaPremiumTheme.PAD_H - GLOW_ROOM)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", ArenaPremiumTheme.px(8) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", ArenaPremiumTheme.px(6) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func _build() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_season_card = null
	_ranked_card = null
	_friends_tile = null
	_duels_tile = null
	_mount_season_hero()
	_mount_ranked_card()
	_match_row()
	_module_grid()
	_local_tasks_row()
	_fit_height.call_deferred()


func _fit_height() -> void:
	if not is_instance_valid(_season_card) or not is_instance_valid(_scroll):
		return
	var grid: Node = _body.get_node_or_null("ModuleGrid")
	var tiles: Array = grid.get_children() if grid != null else []
	ArenaPremiumTheme.fit_tall(_body, _scroll.size.y - ArenaPremiumTheme.px(GLOW_ROOM * 2.0), Vector2(11, 16), [
		[[_season_card], 150, 165], [[_ranked_card], 64, 68],
		[(_body.get_node("MatchGrid").get_children() if _body.has_node("MatchGrid") else []), 64, 76], [tiles.slice(0, 2), 76, 86],
		[tiles.slice(2, 4), 76, 86], [[_body.get_node_or_null("LocalTasks")], 56, 62]])


func _mount_season_hero() -> void:
	_season_card = SeasonHeroCard.new()
	_body.add_child(_season_card)
	_season_card.explore_pressed.connect(_on_explore_season)
	if not OnlineService.configured() or not OnlineService.enabled("FEATURE_ONLINE_AUTH"):
		_season_card.show_offline()
		return
	if not OnlineService.enabled("FEATURE_SEASONS"):
		_season_card.show_unavailable("OS19_SEASON_COMING")
		return
	if OnlineService.player.is_empty():
		_season_card.show_signed_out()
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


## OS-37: Quick Match (real player, server queue) and AI Battle (pick a bot; also offline).
func _match_row() -> void:
	var grid := GridContainer.new()
	grid.name = "MatchGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", ArenaPremiumTheme.px(ArenaPremiumTheme.GAP))
	_body.add_child(grid)
	var quick := CompetitionModuleTile.new()
	quick.name = "QuickMatchTile"
	grid.add_child(quick)
	var quick_on: bool = OnlineService.enabled("FEATURE_QUICK_MATCH")
	quick.configure("OS37_QUICK_MATCH", "OS37_QUICK_MATCH_DESC" if quick_on else "OS19_COMING_SOON",
		ArenaPremiumTheme.texture("ic_swords"), Color("#22D3EE"), Color("#2F8FB8"), true)
	quick.pressed.connect(SceneRouter.quick_match.bind(self) if quick_on and not OnlineService.player.is_empty()
		else (_sign_in if quick_on else _coming_soon.bind("OS37_QUICK_MATCH_COMING")))
	var ai := CompetitionModuleTile.new()
	ai.name = "AiBattleTile"
	grid.add_child(ai)
	var ai_on: bool = AiBattleUi.available(AiBattleStore.new())
	ai.configure("OS37_AI_BATTLE", "OS37_AI_BATTLE_DESC" if ai_on else "OS19_COMING_SOON",
		ArenaPremiumTheme.texture("hero_robot"), Color("#7954E8"), Color("#22D3EE"), true)
	ai.pressed.connect(SceneRouter.ai_battle if ai_on else _coming_soon.bind("OS37_AI_BATTLE_COMING"))


func _module_grid() -> void:
	var grid := GridContainer.new()
	grid.name = "ModuleGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", ArenaPremiumTheme.px(ArenaPremiumTheme.GAP))
	grid.add_theme_constant_override("v_separation", ArenaPremiumTheme.px(ArenaPremiumTheme.GAP))
	_body.add_child(grid)
	_add_module(grid, "OS30_LEADERBOARDS", "OS30_LEADERBOARDS_DESC", ArenaPremiumTheme.texture("leaderboard_trophy"),
		Color("#2FA8D8"), Color("#5B4BC4"),
		OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"), _open_leaderboards, "OS19_LEADERBOARDS_DISABLED")
	_duels_tile = _add_module(grid, "OS30_DUELS", "OS30_DUELS_DESC", ArenaPremiumTheme.texture("duel_swords"),
		Color("#8B5CF6"), Color("#6D4BD8"),
		OnlineService.enabled("FEATURE_DUELS"), _open_duels, "OS19_DUELS_COMING")
	_friends_tile = _add_module(grid, "OS30_FRIENDS", "OS30_FRIENDS_DESC", ArenaPremiumTheme.texture("friends_group"),
		Color("#27C8DB"), Color("#2F8FB8"),
		OnlineService.enabled("FEATURE_FRIENDS"), _open_friends, "OS19_FRIENDS_COMING")
	_add_module(grid, "OS30_DAILY", "OS30_DAILY_DESC", ArenaPremiumTheme.texture("daily_calendar"),
		Color("#9D5CFF"), Color("#7B4BE0"),
		OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"), _open_daily, "OS19_DAILY_COMING")
	_refresh_friends_badge()
	_refresh_duels_badge()


func _add_module(parent: GridContainer, title: String, detail: String, art: Texture2D, accent: Color,
		accent_end: Color, enabled: bool, action: Callable, coming_key: String) -> CompetitionModuleTile:
	var tile := CompetitionModuleTile.new()
	parent.add_child(tile)
	tile.configure(title, detail if enabled else "OS19_COMING_SOON", art, accent, accent_end, true)
	var run: Callable = action if enabled else _coming_soon.bind(coming_key)
	if enabled and OnlineService.player.is_empty() and title != "OS30_LEADERBOARDS":
		run = _sign_in
	tile.pressed.connect(run)
	return tile


func _local_tasks_row() -> void:
	var row := GradientCard.new(ArenaPremiumTheme.tile_card(Color("#2FB8D8"), Color("#7A4BE0"),
		Color(ArenaPremiumTheme.PURPLE, 0.14)), Vector4(14, 8, 16, 8))
	row.name = "LocalTasks"
	row.custom_minimum_size.y = ArenaPremiumTheme.px(56)
	_body.add_child(row)
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", ArenaPremiumTheme.px(14))
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.content.add_child(inner)
	inner.add_child(IllustratedIcon.new("local_clipboard", 38))
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 0)
	inner.add_child(copy)
	var title := ArenaPremiumTheme.label(row, "OS30_LOCAL_TASKS", ArenaPremiumTheme.FONT_LIST_TITLE, ArenaPremiumTheme.TEXT, 0.9)
	copy.add_child(title)
	var body := ArenaPremiumTheme.label(row, "OS30_LOCAL_TASKS_DESC", 11.5,
		ArenaPremiumTheme.TEXT_SECONDARY)
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(body)
	inner.add_child(ArenaPremiumTheme.icon("arrow_right", 18, Color("#C9D2F0")))
	row.make_pressable("ARENA_LOCAL_TASKS")
	row.pressed.connect(SceneRouter.progression.bind(&"dashboard"))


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
	if _season_card != null and _season_card.state == &"offline":
		_reconnect()
	elif not OnlineService.enabled("FEATURE_SEASONS"):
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


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(Color("#090A11") if SettingsService.high_contrast else ArenaPremiumTheme.BG)
	if is_instance_valid(_backdrop):
		_backdrop.visible = not SettingsService.high_contrast
		_backdrop.sync_motion()

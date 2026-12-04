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
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	if OnlineService.enabled("FEATURE_SEASONS"):
		ProgressionWidgets.text(column, "OS19_SEASON_TITLE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		column.add_child(row)
		var icon := TextureRect.new()
		icon.texture = ArcadeIcons.texture(&"trophy")
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = DesignTokens.REWARD
		row.add_child(icon)
		ProgressionWidgets.text(row, "OS19_SEASON_RANK_PLACEHOLDER", DesignTokens.HEADING)
		ProgressionWidgets.text(column, "OS19_SEASON_DETAIL_PLACEHOLDER", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		var bar := ProgressionWidgets.meter(column, 0, 1)
		bar.modulate = DesignTokens.ACCENT
		ProgressionWidgets.action(column, "OS19_OPEN_SEASON", _coming_soon.bind("OS19_SEASON_COMING"))
	else:
		ProgressionWidgets.text(column, "OS19_SEASON_TITLE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		ProgressionWidgets.text(column, "OS19_COMING_SOON", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)


func _ranked_button() -> void:
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		ProgressionWidgets.action(_body, "OS19_PLAY_RANKED", _open_ranked, true)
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
	_module(grid, "OS19_FRIENDS", "OS19_FRIENDS_DESC", &"profile",
		OnlineService.enabled("FEATURE_FRIENDS"), _open_friends, "OS19_FRIENDS_COMING")
	_module(grid, "OS19_DUELS", "OS19_DUELS_DESC", &"play",
		OnlineService.enabled("FEATURE_DUELS"), _open_duels, "OS19_DUELS_COMING")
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


func _open_friends() -> void:
	SceneRouter.online(&"friends")


func _open_duels() -> void:
	SceneRouter.online(&"duels")


func _open_daily() -> void:
	SceneRouter.online(&"online_daily")


func _open_ranked() -> void:
	SceneRouter.online(&"ranked")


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

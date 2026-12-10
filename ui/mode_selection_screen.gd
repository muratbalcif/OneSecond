extends SafeScreen

## OS-39 Game Modes: circular back button, centered title and one premium card per mode.

const T = preload("res://ui/design_system/arena_premium_theme.gd")


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(T.GM_PAD_H) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(18))
	page.add_child(column)
	column.add_child(_header())
	var library: Button = GameModesKit.secondary_button("LIBRARY_OPEN", &"challenges")
	library.name = "Library"
	library.pressed.connect(SceneRouter.library)
	column.add_child(library)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var cards := GridContainer.new()
	cards.name = "ModeGrid"
	cards.columns = 1
	cards.add_theme_constant_override("v_separation", T.px(T.GM_CARD_GAP))
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cards)
	for definition: GameModeDefinition in GameModeRegistry.new().definitions:
		var category: StringName = SaveService.store.preferred_category() if definition.category_required else &""
		var duration: int = SaveService.store.round_duration_ms
		if duration not in definition.supported_durations:
			duration = definition.default_duration_ms
		var show_best: bool = definition.record_eligible and definition.id != &"zen" \
			and (not definition.category_required or not category.is_empty())
		var card := PremiumGameModeCard.for_mode(definition,
			SaveService.store.best_for_mode(definition.id, duration, category) if show_best else 0, show_best)
		card.chosen.connect(SceneRouter.configure_mode)
		cards.add_child(card)
	await get_tree().process_frame
	for index: int in range(cards.get_child_count()):
		GameModesKit.enter(cards.get_child(index) as Control, index)


func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(GameModesKit.back_button(SceneRouter.menu, "ACTION_MENU"))
	var title: Label = GameModesKit.text(self, "HOME_GAME_MODES", "screen_title", T.GM_TEXT, 1.1)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	var balance := Control.new()
	balance.custom_minimum_size.x = T.px(48)
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(balance)
	return row

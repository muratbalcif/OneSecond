extends SafeScreen

## OS-39 Game Modes: circular back button, centered title and one premium card per mode.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const CARD_GAP: float = 9.0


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
	column.add_theme_constant_override("separation", T.px(12))
	page.add_child(column)
	column.add_child(_header())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", T.px(CARD_GAP))
	scroll.add_child(list)
	var cards := GridContainer.new()
	cards.name = "ModeGrid"
	cards.columns = 1
	cards.add_theme_constant_override("v_separation", T.px(CARD_GAP))
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(cards)
	var library: Button = GameModesKit.secondary_button("LIBRARY_OPEN", &"challenges")
	library.name = "Library"
	library.mouse_filter = Control.MOUSE_FILTER_PASS # A swipe that starts here still scrolls the list.
	library.pressed.connect(SceneRouter.library)
	list.add_child(library)
	for definition: GameModeDefinition in GameModeRegistry.new().definitions:
		var category: StringName = SaveService.store.preferred_category() if definition.category_required else &""
		var duration: int = SaveService.store.round_duration_ms
		if duration not in definition.supported_durations:
			duration = definition.default_duration_ms
		var show_best: bool = definition.record_eligible and definition.id != &"zen" \
			and (not definition.category_required or not category.is_empty())
		var card := PremiumGameModeCard.for_mode(definition,
			SaveService.store.best_for_mode(definition.id, duration, category) if show_best else 0, show_best)
		card.selected = definition.id == SaveService.store.preferred_mode()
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
	var titles := VBoxContainer.new()
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	row.add_child(titles)
	var title: Label = T.label(self, "HOME_GAME_MODES", 24.0, T.GM_TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(title)
	var subtitle: Label = T.label(self, "MODES_SUBTITLE", 13.5, T.GM_TEXT_SECONDARY)
	subtitle.name = "Subtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titles.add_child(subtitle)
	var balance := Control.new()
	balance.custom_minimum_size.x = T.px(48)
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(balance)
	return row

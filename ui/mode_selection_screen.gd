extends SafeScreen


func _ready() -> void:
	super()
	var back: Button = button("ACTION_MENU", SceneRouter.menu)
	back.icon = ArcadeIcons.texture(&"back")
	back.add_theme_constant_override("icon_max_width", DesignTokens.ICON)
	label("SELECT_MODE", DesignTokens.HEADING)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", 24)
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cards)
	for definition: GameModeDefinition in GameModeRegistry.new().definitions:
		var card := GameModeCard.new()
		card.definition = definition
		if definition.id != &"zen":
			var duration: int = SaveService.store.round_duration_ms
			var category: StringName = SaveService.store.preferred_category() if definition.id == &"category_master" else &""
			if duration not in definition.supported_durations:
				duration = definition.default_duration_ms
			if definition.id != &"category_master" or not category.is_empty():
				card.best = tr("MODE_BEST_SCORE") % SaveService.store.best_for_mode(definition.id, duration, category)
		card.chosen.connect(SceneRouter.configure_mode)
		cards.add_child(card)

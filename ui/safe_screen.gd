class_name SafeScreen
extends Control

const INSET: int = DesignTokens.INSET

var content: VBoxContainer
var _margin: MarginContainer
var _background: ArcadeBackdrop
var _shell: VBoxContainer
var _navigation: ArcadeBottomNavigation
var _banner_slot: Control
var _base_theme: Theme
var _contrast_theme: Theme


func _ready() -> void:
	_base_theme = ArcadeTheme.premium(theme)
	theme = _base_theme
	_background = ArcadeBackdrop.new()
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SettingsService.changed.connect(_apply_accessibility)
	_apply_accessibility()

	_margin = MarginContainer.new()
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell = VBoxContainer.new()
	_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shell.add_theme_constant_override("separation", DesignTokens.SPACING[4])
	_margin.add_child(_shell)
	content = VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shell.add_child(content)
	if _shows_bottom_navigation():
		_navigation = ArcadeBottomNavigation.new()
		_navigation.leave = leave_by_navigation
		_navigation.active_destination = _active_destination()
		_shell.add_child(_navigation)
		# Once this screen has settled, load the other tabs' scenes on a worker thread.
		get_tree().create_timer(0.6).timeout.connect(SceneRouter.prefetch_tabs)
	_banner_slot = Control.new()
	_banner_slot.name = "BannerSlot"
	_banner_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_slot.visible = false
	_shell.add_child(_banner_slot)
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	_prepare_scrolling.call_deferred(self)
	get_tree().node_added.connect(_on_node_added)
	if not MonetizationService.banner_reservation_changed.is_connected(_on_banner_reservation_changed):
		MonetizationService.banner_reservation_changed.connect(_on_banner_reservation_changed)
	_sync_banner_placement.call_deferred()
	_on_banner_reservation_changed(MonetizationService.banner_reserved_height())


func _on_node_added(node: Node) -> void:
	if is_ancestor_of(node):
		# By id: the node may be freed before the deferred call runs.
		_prepare_added.call_deferred(node.get_instance_id())


func _prepare_added(id: int) -> void:
	var node := instance_from_id(id) as Node
	if node != null:
		_prepare_scrolling(node)


## Touch screens scroll by dragging; visible bars steal width and push cards against the right edge.
## Cards and buttons stop input by default, which swallows the drag before it reaches the ScrollContainer.
func _prepare_scrolling(node: Node) -> void:
	if node is ScrollContainer:
		var scroll := node as ScrollContainer
		# Small finger jitter on a tap must not start a scroll.
		scroll.scroll_deadzone = ArenaPremiumTheme.px(10)
		if scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO:
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		if scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO:
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	elif node is Control and _passes_drag(node as Control):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	for child: Node in node.get_children():
		_prepare_scrolling(child)


func _passes_drag(control: Control) -> bool:
	# Buttons must keep STOP so taps still register on phones; ScrollContainer would
	# otherwise treat finger jitter as a drag and cancel the press.
	if control.mouse_filter != Control.MOUSE_FILTER_STOP or control is BaseButton \
			or control is Range or control is LineEdit or control is TextEdit:
		return false
	var parent: Node = control.get_parent()
	while parent != null and parent != self:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_instance_valid(_margin):
		_update_insets.call_deferred()
	elif what == NOTIFICATION_PREDELETE and MonetizationService != null \
			and MonetizationService.banner_reservation_changed.is_connected(_on_banner_reservation_changed):
		MonetizationService.banner_reservation_changed.disconnect(_on_banner_reservation_changed)


func _sync_banner_placement() -> void:
	var page: StringName = &""
	if "page" in self:
		var value: Variant = get("page")
		if value is StringName:
			page = value
		elif value is int:
			# MenuScreen.Page: MENU=0 is Home; SETTINGS/GAME_OVER use dedicated scenes.
			page = &"home" if int(value) == 0 else &"hidden"
		elif value is String:
			page = StringName(value)
	MonetizationService.sync_banner_screen(scene_file_path, page)


func _on_banner_reservation_changed(height: int) -> void:
	if not is_instance_valid(_banner_slot):
		return
	var reserved: int = maxi(0, height)
	_banner_slot.custom_minimum_size = Vector2(0, reserved)
	_banner_slot.visible = reserved > 0


func _apply_accessibility() -> void:
	refresh_cosmetic_background()
	if SettingsService.high_contrast and _contrast_theme == null:
		_contrast_theme = ArcadeTheme.high_contrast(_base_theme)
	theme = _contrast_theme if SettingsService.high_contrast else _base_theme


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(Color("#090A11") if SettingsService.high_contrast else CosmeticService.background_color())


func _unhandled_input(event: InputEvent) -> void:
	if is_back_input(event):
		handle_back()
		get_viewport().set_input_as_handled()


static func is_back_input(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or (
		event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed)


func leave_by_navigation(next: Callable) -> void:
	next.call()


func handle_back() -> void:
	if scene_file_path != "res://scenes/main_menu.tscn":
		SceneRouter.menu()


func _update_insets() -> void:
	var safe: Rect2 = get_viewport_rect()
	if OS.has_feature("mobile"):
		var physical: Rect2i = DisplayServer.get_display_safe_area()
		if physical.has_area():
			safe = get_viewport().get_screen_transform().affine_inverse() * Rect2(physical)
	_apply_safe_rect(safe, get_viewport_rect())


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	_margin.add_theme_constant_override("margin_left", INSET + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_top", INSET + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_right", INSET + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_bottom", INSET + ceili(maxf(0, bounds.end.y - safe.end.y)))


func spacer() -> void:
	var item := Control.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(item)


func label(message: String, font_size: int = DesignTokens.HEADING, color: Color = DesignTokens.TEXT_PRIMARY) -> Label:
	var item := Label.new()
	item.text = message
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	content.add_child(item)
	return item


func button(message: String, action: Callable, primary: bool = false) -> Button:
	var item := ArcadeButton.new()
	item.text = message
	item.pressed.connect(action)
	item.primary = primary
	content.add_child(item)
	return item


## Compact page header: back chevron on the left, centered title.
func header(title_key: String, back: Callable, back_key: String = "ACTION_MENU") -> Label:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	content.add_child(row)
	var back_button := Button.new()
	back_button.flat = true
	back_button.icon = ArcadeIcons.texture(&"back")
	back_button.expand_icon = true
	back_button.custom_minimum_size = Vector2(DesignTokens.TOUCH, DesignTokens.TOUCH)
	back_button.tooltip_text = tr(back_key)
	back_button.accessibility_name = back_button.tooltip_text
	back_button.add_theme_constant_override("icon_max_width", 56)
	back_button.pressed.connect(back)
	row.add_child(back_button)
	var title := Label.new()
	title.text = title_key
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING + 8)
	var bold := FontVariation.new()
	bold.base_font = title.get_theme_default_font()
	bold.variation_embolden = 0.8
	title.add_theme_font_override("font", bold)
	row.add_child(title)
	var balance := Control.new()
	balance.custom_minimum_size.x = DesignTokens.TOUCH
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(balance)
	return title


func _shows_bottom_navigation() -> bool:
	# Settings is a secondary screen reached from Profile; it returns with its own back button.
	# Active competitive matches (ranked.tscn) hide navigation like Classic gameplay.
	# OS-39: Mode Detail is a pre-game step with its own back button and Play CTA.
	return not scene_file_path in ["res://scenes/gameplay.tscn", "res://scenes/tutorial.tscn", "res://scenes/ranked_gameplay.tscn",
		"res://scenes/ranked.tscn", "res://scenes/settings.tscn", "res://scenes/mode_configuration.tscn"]


func _active_destination() -> int:
	match scene_file_path:
		"res://scenes/main_menu.tscn", "res://scenes/game_over.tscn":
			return 0
		"res://scenes/mode_selection.tscn":
			return 4
		"res://scenes/cosmetic_shop.tscn":
			return 2
		"res://scenes/progression.tscn":
			return 3 if get("page") in [&"profile", &"dashboard", &"edit_profile", &"achievements"] else -1
		"res://scenes/statistics.tscn":
			return 3 # Statistics belongs to the Profile section.
		"res://scenes/competition.tscn", "res://scenes/competition_leaderboards.tscn", \
		"res://scenes/ranked_dashboard.tscn", "res://scenes/ranked_result.tscn", \
		"res://scenes/daily_dashboard.tscn", "res://scenes/daily_result.tscn", \
		"res://scenes/online.tscn", "res://scenes/ranked.tscn", "res://scenes/season_dashboard.tscn", \
		"res://scenes/ai_battle.tscn", "res://scenes/matchmaking.tscn", "res://scenes/ai_battle_result.tscn", \
		"res://scenes/duels_dashboard.tscn", "res://scenes/duel_result.tscn":
			return 1
		_:
			return -1

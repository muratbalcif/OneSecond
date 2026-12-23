extends SafeScreen

## Notification Center: fixed header with the unread count, one scrolling row of category chips, an unread / mark
## all toolbar, Today / Yesterday / Earlier sections, cursor pagination, designed loading / empty / offline / error
## states, read + delete sync and allowlisted deep links.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
## Icon and accent per server category.
const LOOK: Dictionary[String, Array] = {
	"social": ["res://assets/arena/friends_group.svg", Color("#22E6EF")],
	"duels": ["res://assets/arena/duel_swords.svg", Color("#F43FC1")],
	"challenges": ["res://assets/arena/mission_target.svg", Color("#F43F88")],
	"rewards": ["res://assets/arena/reward_chest.svg", Color("#FCD34D")],
	"seasons": ["res://assets/arena/leaderboard_trophy.svg", Color("#FCD34D")],
	"achievements": ["res://assets/statistics/st_star.svg", Color("#A855F7")],
	"reminders": ["res://assets/statistics/st_clock.svg", Color("#329DFF")],
	"announcements": ["res://assets/settings/bell.svg", Color("#FCD34D")],
}

## Inbox seam: NotificationService, or a fake with the same methods in tests.
var inbox: Object = NotificationService
var _controls: VBoxContainer
var _chips: Dictionary[String, Button] = {}
var _toggle: PremiumToggle
var _count: Label
var _status: Label
var _scroll: ScrollContainer
var _list: VBoxContainer
var _filter: String = ""
var _unread_only: bool = false
var _cursor: String = ""
var _items: Array[Dictionary] = []
var _generation: int = 0
var _loading: bool = false
var _acting: bool = false


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(16) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column: VBoxContainer = _column(page, 10)
	_header(column)
	_controls = _column(column, 10)
	_build_controls()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_list = _column(_scroll, 8)
	_list.name = "NotificationList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inbox.connect("unread_count_changed", _show_count)
	_show_count(int(inbox.get("unread_count")))
	NotificationService._track("inbox_opened", {})
	_reload()


func _header(parent: Node) -> void:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	row.add_child(GameModesKit.back_button(SceneRouter.menu))
	var titles: VBoxContainer = _column(row, 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: Label = T.label(self, "NOTIF_CENTER_TITLE", 24.0, T.GM_TEXT, 1.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(title)
	_count = T.label(self, "", 13.0, T.GM_CYAN, 0.5)
	_count.name = "UnreadCount"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titles.add_child(_count)
	var balance := Control.new()
	balance.custom_minimum_size.x = T.px(48)
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(balance)


func _show_count(count: int) -> void:
	_count.text = tr("NOTIF_UNREAD_COUNT") % count
	_count.visible = count > 0


func _build_controls() -> void:
	var strip := ScrollContainer.new()
	strip.name = "Filters"
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.follow_focus = true
	_controls.add_child(strip)
	var chips := HBoxContainer.new()
	chips.mouse_filter = Control.MOUSE_FILTER_PASS
	chips.add_theme_constant_override("separation", T.px(8))
	strip.add_child(chips)
	for category: String in [""] + NotificationService.CATEGORIES:
		var chip := Button.new()
		chip.name = "Chip_" + ("all" if category.is_empty() else category)
		chip.toggle_mode = true
		chip.text = "NOTIF_FILTER_ALL" if category.is_empty() else "NOTIF_CATEGORY_" + category.to_upper()
		chip.mouse_filter = Control.MOUSE_FILTER_PASS # A swipe that starts on a chip scrolls the row.
		chip.custom_minimum_size.y = T.px(44)
		chip.add_theme_font_size_override("font_size", T.px(13))
		chip.add_theme_font_override("font", T.font(self, 0.6))
		if not category.is_empty():
			chip.icon = load(LOOK[category][0])
			chip.add_theme_constant_override("icon_max_width", T.px(18))
			chip.add_theme_constant_override("h_separation", T.px(6))
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var active: bool = state.contains("pressed")
			chip.add_theme_stylebox_override(state, _pill(Color("#0F3A44") if active else Color("#171D36"),
				T.GM_CYAN if active else Color("#343B61")))
		for state: String in ["font_color", "font_hover_color"]:
			chip.add_theme_color_override(state, T.GM_TEXT_SECONDARY)
		for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
			chip.add_theme_color_override(state, T.GM_CYAN)
		chip.pressed.connect(_select.bind(category))
		chips.add_child(chip)
		_chips[category] = chip
	var bar := HBoxContainer.new()
	bar.name = "Toolbar"
	bar.add_theme_constant_override("separation", T.px(8))
	_controls.add_child(bar)
	var unread: GradientCard = _tool(bar, "UnreadOnly", "NOTIF_FILTER_UNREAD")
	_toggle = PremiumToggle.new(_unread_only)
	unread.content.get_child(0).add_child(_toggle)
	unread.pressed.connect(func() -> void:
		_unread_only = not _unread_only
		_toggle.set_on(_unread_only)
		_reload())
	_tool(bar, "MarkAllRead", "NOTIF_MARK_ALL_READ", ArcadeIcons.texture(&"check")).pressed.connect(_mark_all)
	_status = T.label(self, "NOTIF_ACTION_FAILED", 13.0, T.GM_ERROR, 0.5)
	_status.name = "ActionStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	_controls.add_child(_status)


func _tool(parent: Node, node_name: String, key: String, glyph: Texture2D = null) -> GradientCard:
	var card := GradientCard.new(T.gm_card(Color("#343B61"), Color("#343B61"), 0.0, 14.0), Vector4(10, 6, 10, 6))
	card.name = node_name
	card.custom_minimum_size.y = T.px(46)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	card.content.add_child(row)
	if glyph != null:
		var art: TextureRect = T.icon("", 16)
		art.texture = glyph
		row.add_child(art)
	var caption: Label = T.label(self, key, 12.0, T.GM_TEXT, 0.4)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(caption)
	card.make_pressable(key, 14.0)
	return card


static func _pill(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(maxi(2, T.px(1)))
	style.set_corner_radius_all(T.px(22))
	style.content_margin_left = T.px(14)
	style.content_margin_right = T.px(14)
	return style


func _select(category: String) -> void:
	_filter = category
	_reload()


func _mark_all() -> void:
	if _acting:
		return
	_acting = true
	var done: bool = await inbox.mark_all_read(_filter)
	_acting = false
	if not is_inside_tree():
		return
	if done:
		_reload()
	_status.visible = not done


func _reload() -> void:
	_generation += 1
	_loading = false # A reply for the previous filter is dropped by its generation.
	_cursor = ""
	_items.clear()
	_status.visible = false
	_scroll.scroll_vertical = 0
	for category: String in _chips:
		_chips[category].set_pressed_no_signal(category == _filter)
	_clear()
	_controls.visible = false
	if not OnlineService.enabled("FEATURE_NOTIFICATION_INBOX"):
		_state("Unavailable", "res://assets/settings/bell.svg", "NOTIF_CENTER_UNAVAILABLE", "")
		return
	if OnlineService.player.is_empty():
		_state("SignIn", "res://assets/settings/lock.svg", "OS10_AUTH_REQUIRED", "", "OS10_SIGN_IN",
			SceneRouter.auth.bind(&"sign_in"))
		return
	_controls.visible = true
	_skeleton()
	_load_page()


func _clear() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()


func _skeleton() -> void:
	for i: int in 5:
		var block := Panel.new()
		block.name = "Skeleton%d" % i
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1, 1, 1, 0.06)
		style.set_corner_radius_all(T.px(16))
		block.add_theme_stylebox_override("panel", style)
		block.custom_minimum_size.y = T.px(72)
		_list.add_child(block)
		if not T.reduced_motion():
			var pulse: Tween = block.create_tween().set_loops()
			pulse.tween_property(block, "modulate:a", 0.45, 0.6).set_delay(0.08 * i)
			pulse.tween_property(block, "modulate:a", 1.0, 0.6)


func _load_page() -> void:
	if _loading:
		return
	_loading = true
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await inbox.fetch_page(_cursor, _filter, _unread_only)
	if generation != _generation or not is_inside_tree():
		return
	_loading = false
	if not reply.ok() or not reply.data is Dictionary:
		if _items.is_empty():
			_clear()
			var offline: bool = reply.status == 0
			_state("Offline" if offline else "LoadError", "res://assets/icons/warning.svg",
				"NOTIF_OFFLINE_TITLE" if offline else "NOTIF_LOAD_FAILED", "NOTIF_OFFLINE_BODY" if offline else "NOTIF_LOAD_FAILED_BODY",
				"NOTIF_RETRY", _reload)
		else:
			# Loaded items stay; the button at the end retries the same page.
			(_list.get_node("LoadMore") as Button).text = "NOTIF_RETRY"
			_status.visible = true
		return
	_status.visible = false
	for item: Variant in reply.data.get("items", []):
		if item is Dictionary:
			_items.append(item)
	_cursor = str(reply.data.get("next_cursor", "")) if reply.data.get("next_cursor") != null else ""
	_render()
	inbox.refresh_unread()


func _render() -> void:
	_clear()
	if _items.is_empty():
		if not _cursor.is_empty():
			_skeleton()
			_load_page()
		elif _unread_only:
			_state("Empty", "res://assets/settings/check_badge.svg", "NOTIF_EMPTY_UNREAD", "NOTIF_EMPTY_UNREAD_BODY")
		else:
			_state("Empty", "res://assets/settings/bell.svg" if _filter.is_empty() else str(LOOK[_filter][0]),
				"NOTIF_EMPTY", "NOTIF_EMPTY_BODY")
		return
	var section: String = ""
	for item: Dictionary in _items:
		var bucket: String = section_for(str(item.get("created_at", "")), int(Time.get_unix_time_from_system()))
		if bucket != section:
			section = bucket
			_list.add_child(T.label(self, bucket, 15.0, T.GM_TEXT, 0.8))
		_card(item)
	if not _cursor.is_empty():
		var load_more := NeonButton.new("NOTIF_LOAD_MORE", T.gm_secondary_button(), 46)
		load_more.name = "LoadMore"
		load_more.set_ink(T.GM_TEXT)
		load_more.mouse_filter = Control.MOUSE_FILTER_PASS
		load_more.pressed.connect(_load_page)
		_list.add_child(load_more)


func _state(node_name: String, art_path: String, title: String, body: String, action: String = "",
		run: Callable = Callable()) -> void:
	var column: VBoxContainer = _column(_list, 10)
	column.name = "State_" + node_name
	var gap := Control.new()
	gap.custom_minimum_size.y = T.px(36)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	var art: TextureRect = T.icon("", 72)
	art.texture = load(art_path)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	for line: Array in [[title, 19.0, T.GM_TEXT, 0.9], [body, 14.0, T.GM_TEXT_SECONDARY, 0.0]]:
		if str(line[0]).is_empty():
			continue
		var text: Label = T.label(self, line[0], line[1], line[2], line[3])
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)
	if not action.is_empty():
		var button: NeonButton = GameModesKit.primary_button(action, 52, "")
		button.name = "StateAction"
		button.pressed.connect(run)
		column.add_child(button)


## "NOTIF_TODAY" | "NOTIF_YESTERDAY" | "NOTIF_EARLIER" in the device's local calendar.
static func section_for(created_at: String, now_unix: int) -> String:
	var created: int = Time.get_unix_time_from_datetime_string(created_at.substr(0, 19))
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var day_now: int = floori(float(now_unix + bias) / 86400.0)
	var day_item: int = floori(float(created + bias) / 86400.0)
	if day_item >= day_now:
		return "NOTIF_TODAY"
	if day_item == day_now - 1:
		return "NOTIF_YESTERDAY"
	return "NOTIF_EARLIER"


func _ago(created_at: String) -> String:
	var seconds: float = Time.get_unix_time_from_system() - Time.get_unix_time_from_datetime_string(created_at.substr(0, 19))
	var minutes: int = maxi(1, floori(seconds / 60.0))
	if minutes < 60:
		return tr("OS45_MINUTES_SHORT") % minutes
	if minutes < 1440:
		return tr("OS45_HOURS_SHORT") % floori(minutes / 60.0)
	return tr("OS45_DAYS_SHORT") % floori(minutes / 1440.0)


## Whole card opens the notification; the bin on the right deletes it.
func _card(item: Dictionary) -> void:
	var unread: bool = not bool(item.get("read", false))
	var category: String = str(item.get("category", "social"))
	var look: Array = LOOK.get(category, LOOK["announcements"])
	var accent: Color = look[1]
	var border := Color(accent, 0.55) if unread else Color("#2A3052")
	var card := GradientCard.new(T.gm_card(border, border, 0.0, 16.0), Vector4(12, 10, 50, 10))
	card.surface.apply({"border_width": 1.0, "inner_glow": 0.0, "spot_a": Color(accent, 0.14 if unread else 0.0),
		"fill_a": Color("#1B2242") if unread else Color("#12172D")})
	card.name = "Notification_" + str(item.get("id", ""))
	card.custom_minimum_size.y = T.px(72)
	card.press_scale = 0.98
	_list.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	var art: TextureRect = T.icon("", 40)
	art.texture = load(look[0])
	art.modulate.a = 1.0 if unread else 0.65
	row.add_child(art)
	var texts: VBoxContainer = _column(row, 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	# Only free-text messages carry a title of their own; every other type sends the app name.
	var title: String = str(item.get("title", ""))
	var body: String = str(item.get("body", ""))
	if title.is_empty() or title == "Reflex Rush":
		title = body
		body = ""
	var ink: Color = T.GM_TEXT if unread else T.GM_TEXT_SECONDARY
	_server_text(texts, "Title", title, 14.5, ink, 0.8 if unread else 0.3)
	if not body.is_empty():
		_server_text(texts, "Body", body, 13.0, T.GM_TEXT_SECONDARY, 0.0)
	var meta := HBoxContainer.new()
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_theme_constant_override("separation", T.px(6))
	texts.add_child(meta)
	if unread:
		var dot := Panel.new()
		dot.name = "UnreadDot"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2.ONE * T.px(8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = T.GM_CYAN
		fill.set_corner_radius_all(T.px(4))
		dot.add_theme_stylebox_override("panel", fill)
		meta.add_child(dot)
	var info: Label = _server_text(meta, "Meta", "%s · %s" % [tr("NOTIF_CATEGORY_" + category.to_upper()),
		_ago(str(item.get("created_at", "")))], 12.0, Color("#97A1C2"), 0.2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.make_pressable(title, 16.0)
	card.hit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	card.hit.clip_text = true # The transparent caption must not widen the card.
	card.hit.accessibility_name = "%s, %s" % [title, tr("NOTIF_UNREAD")] if unread else title
	card.pressed.connect(_open.bind(item))
	var bin := Button.new()
	bin.name = "Delete"
	bin.flat = true
	bin.icon = load("res://assets/icons/close.svg")
	bin.expand_icon = true
	bin.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bin.mouse_filter = Control.MOUSE_FILTER_PASS
	bin.custom_minimum_size = Vector2.ONE * T.px(46)
	bin.size_flags_horizontal = Control.SIZE_SHRINK_END
	bin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bin.modulate = Color(1, 1, 1, 0.55)
	bin.tooltip_text = "NOTIF_DELETE"
	bin.accessibility_name = tr("NOTIF_DELETE")
	var room := StyleBoxEmpty.new()
	room.set_content_margin_all(T.px(15))
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		bin.add_theme_stylebox_override(state, room)
	bin.pressed.connect(_delete.bind(item))
	card.add_child(bin)


## Text written by the server: shown as is, never looked up as a translation key.
func _server_text(parent: Node, node_name: String, text: String, size_px: float, color: Color, weight: float) -> Label:
	var item: Label = T.label(self, text, size_px, color, weight)
	item.name = node_name
	item.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


func _column(parent: Node, separation: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(separation))
	parent.add_child(column)
	return column


func _open(item: Dictionary) -> void:
	OnlineService.track_analytics("notification", {"stage":"opened"})
	var id: String = str(item.get("id", ""))
	var link: Dictionary = DeepLinkRouter.parse({"version": DeepLinkRouter.VERSION, "notification_id": id,
		"type": item.get("type", ""), "destination": item.get("destination", ""), "entity_id": item.get("entity_id", "")})
	inbox.mark_opened(id) # Finishes in the service; a slow network must not hold the navigation.
	if link["destination"] == DeepLinkRouter.FALLBACK:
		item["read"] = true
		_render()
		return
	inbox.open_link(link)


func _delete(item: Dictionary) -> void:
	if _acting:
		return
	_acting = true
	var done: bool = await inbox.delete_notification(str(item.get("id", "")))
	_acting = false
	if not is_inside_tree():
		return
	_status.visible = not done
	if done:
		_items.erase(item)
		_render()

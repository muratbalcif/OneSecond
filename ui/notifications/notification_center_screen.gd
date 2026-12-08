extends SafeScreen

## OS-40 Notification Center: category filters, unread toggle, Today / Yesterday / Earlier sections, cursor
## pagination, skeleton / empty / offline / retry states, read + delete sync and allowlisted deep links.

const FILTERS: Array[String] = ["", "social", "duels", "challenges", "rewards", "seasons"]

var _body: VBoxContainer
var _list: VBoxContainer
var _filter: String = ""
var _unread_only: bool = false
var _cursor: String = ""
var _items: Array[Dictionary] = []
var _generation: int = 0
var _loading: bool = false


func _ready() -> void:
	super()
	header("NOTIF_CENTER_TITLE", SceneRouter.menu)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_body)
	_track_open()
	_reload()


func _track_open() -> void:
	NotificationService._track("inbox_opened", {})


func _reload() -> void:
	_generation += 1
	_cursor = ""
	_items.clear()
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if not OnlineService.enabled("FEATURE_NOTIFICATION_INBOX"):
		ProgressionWidgets.text(_body, "NOTIF_CENTER_UNAVAILABLE")
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", SceneRouter.auth.bind(&"sign_in"), true)
		return
	_controls()
	_list = VBoxContainer.new()
	_list.name = "NotificationList"
	_list.add_theme_constant_override("separation", 10)
	_body.add_child(_list)
	_skeleton()
	_load_page()


func _controls() -> void:
	var filters := HFlowContainer.new()
	filters.name = "Filters"
	filters.add_theme_constant_override("h_separation", 8)
	filters.add_theme_constant_override("v_separation", 8)
	_body.add_child(filters)
	for category: String in FILTERS:
		var chip := Button.new()
		chip.toggle_mode = true
		chip.button_pressed = category == _filter
		chip.text = "NOTIF_FILTER_ALL" if category.is_empty() else "NOTIF_CATEGORY_" + category.to_upper()
		chip.pressed.connect(func() -> void:
			_filter = category
			_reload())
		filters.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	var unread := CheckButton.new()
	unread.name = "UnreadOnly"
	unread.text = "NOTIF_FILTER_UNREAD"
	unread.button_pressed = _unread_only
	unread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unread.toggled.connect(func(on: bool) -> void:
		_unread_only = on
		_reload())
	row.add_child(unread)
	ProgressionWidgets.action(row, "NOTIF_MARK_ALL_READ", func() -> void:
		if await NotificationService.mark_all_read(_filter):
			_reload())


func _skeleton() -> void:
	for i: int in 3:
		var block := ColorRect.new()
		block.name = "Skeleton%d" % i
		block.color = Color(1, 1, 1, 0.06)
		block.custom_minimum_size.y = 72
		_list.add_child(block)


func _clear_skeleton() -> void:
	for child: Node in _list.get_children():
		if child.name.begins_with("Skeleton"):
			_list.remove_child(child)
			child.queue_free()


func _load_page() -> void:
	if _loading:
		return
	_loading = true
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await NotificationService.fetch_page(_cursor, _filter, _unread_only)
	_loading = false
	if generation != _generation or not is_inside_tree():
		return
	_clear_skeleton()
	var more: Node = _list.get_node_or_null("LoadMore")
	if more != null:
		_list.remove_child(more)
		more.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_list, "NOTIF_OFFLINE" if reply.status == 0 else "NOTIF_LOAD_FAILED")
		ProgressionWidgets.action(_list, "NOTIF_RETRY", _reload, true)
		return
	var page: Array = reply.data.get("items", [])
	for item: Variant in page:
		if item is Dictionary:
			_items.append(item)
	_cursor = str(reply.data.get("next_cursor", "")) if reply.data.get("next_cursor") != null else ""
	_render()
	NotificationService.refresh_unread()


func _render() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if _items.is_empty():
		ProgressionWidgets.text(_list, "NOTIF_EMPTY")
		return
	var section: String = ""
	for item: Dictionary in _items:
		var bucket: String = section_for(str(item.get("created_at", "")), int(Time.get_unix_time_from_system()))
		if bucket != section:
			section = bucket
			var heading := label(bucket, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
			heading.get_parent().remove_child(heading)
			_list.add_child(heading)
		_card(item)
	if not _cursor.is_empty():
		var load_more := Button.new()
		load_more.name = "LoadMore"
		load_more.text = "NOTIF_LOAD_MORE"
		load_more.pressed.connect(_load_page)
		_list.add_child(load_more)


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


func _card(item: Dictionary) -> void:
	var unread: bool = not bool(item.get("read", false))
	var card: VBoxContainer = ProgressionWidgets.card(_list)
	card.name = "Notification_" + str(item.get("id", ""))
	var title: Label = ProgressionWidgets.text(card, str(item.get("body", "")), DesignTokens.BODY,
		DesignTokens.TEXT_PRIMARY if unread else DesignTokens.TEXT_SECONDARY)
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var meta: String = TranslationServer.translate("NOTIF_CATEGORY_" + str(item.get("category", "social")).to_upper())
	if unread:
		meta += " • " + TranslationServer.translate("NOTIF_UNREAD")
	var info: Label = ProgressionWidgets.text(card, meta, DesignTokens.CAPTION, DesignTokens.ACCENT if unread else DesignTokens.TEXT_SECONDARY)
	info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	ProgressionWidgets.action(row, "NOTIF_OPEN", _open.bind(item), unread)
	ProgressionWidgets.action(row, "NOTIF_DELETE", _delete.bind(item))


func _open(item: Dictionary) -> void:
	OnlineService.track_analytics("notification", {"stage":"opened"})
	var id: String = str(item.get("id", ""))
	var link: Dictionary = DeepLinkRouter.parse({"version": DeepLinkRouter.VERSION, "notification_id": id,
		"type": item.get("type", ""), "destination": item.get("destination", ""), "entity_id": item.get("entity_id", "")})
	await NotificationService.mark_opened(id)
	if not is_inside_tree():
		return
	if link["destination"] == DeepLinkRouter.FALLBACK:
		item["read"] = true
		_render()
		return
	NotificationService.open_link(link)


func _delete(item: Dictionary) -> void:
	if await NotificationService.delete_notification(str(item.get("id", ""))) and is_inside_tree():
		_items.erase(item)
		_render()

class_name NotificationBell
extends Button

## Home header bell with the unread badge; opens the Notification Center. Hidden unless the inbox is available.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var _badge: Label


func _init() -> void:
	name = "NotificationBell"
	flat = true
	text = ""
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2.ONE * T.px(44)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var art := TextureRect.new()
	art.texture = load("res://assets/settings/bell.svg") as Texture2D
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top"]:
		art.set("offset_" + side, T.px(9))
	for side: String in ["right", "bottom"]:
		art.set("offset_" + side, -T.px(9))
	_badge = Label.new()
	_badge.name = "UnreadBadge"
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.add_theme_font_size_override("font_size", T.px(11))
	_badge.add_theme_color_override("font_color", Color.WHITE)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color("#F052C6")
	pill.set_corner_radius_all(T.px(9))
	pill.content_margin_left = T.px(4)
	pill.content_margin_right = T.px(4)
	_badge.add_theme_stylebox_override("normal", pill)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge)
	_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_badge.custom_minimum_size = Vector2(T.px(18), T.px(18))
	pressed.connect(SceneRouter.notification_center)


func _ready() -> void:
	visible = NotificationService.inbox_available()
	NotificationService.unread_count_changed.connect(_show_count)
	_show_count(NotificationService.unread_count)
	NotificationService.refresh_unread()


func _show_count(count: int) -> void:
	_badge.visible = count > 0
	_badge.text = "99+" if count > 99 else str(count)
	var label: String = TranslationServer.translate("NOTIF_CENTER_TITLE")
	accessibility_name = label if count <= 0 else "%s, %s" % [label, TranslationServer.translate("NOTIF_UNREAD_COUNT") % count]
	tooltip_text = accessibility_name

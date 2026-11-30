class_name ArcadeBottomNavigation
extends PanelContainer

const DESTINATIONS: Array[Dictionary] = [
	{"key": "NAV_HOME", "icon": &"home", "route": 0},
	{"key": "NAV_CHALLENGES", "icon": &"challenges", "route": 1},
	{"key": "NAV_SHOP", "icon": &"shop", "route": 2},
	{"key": "NAV_PROFILE", "icon": &"profile", "route": 3},
]

var active_destination: int = -1


func _ready() -> void:
	name = "BottomNavigation"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = DesignTokens.NAV_HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#14182A")
	panel.border_color = Color("#333A58")
	panel.border_width_top = 2
	panel.set_corner_radius_all(24)
	panel.set_content_margin_all(8)
	add_theme_stylebox_override("panel", panel)
	var row := HBoxContainer.new()
	row.name = "NavigationItems"
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	for index: int in DESTINATIONS.size():
		row.add_child(_make_item(index))


func _make_item(index: int) -> Button:
	var item: Dictionary = DESTINATIONS[index]
	var button := Button.new()
	button.name = String(item["key"])
	button.custom_minimum_size = Vector2(0.0, DesignTokens.NAV_HEIGHT - 16)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.flat = true
	button.tooltip_text = tr(String(item["key"]))
	button.accessibility_name = button.tooltip_text
	var is_active: bool = index == active_destination
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#172B2C", 0.92) if is_active else Color.TRANSPARENT
	fill.set_corner_radius_all(18)
	fill.set_content_margin_all(4)
	button.add_theme_stylebox_override("normal", fill)
	button.add_theme_stylebox_override("hover", _hover_style(is_active))
	button.add_theme_stylebox_override("pressed", _hover_style(true))
	button.add_theme_stylebox_override("focus", _focus_style())
	button.add_theme_color_override("font_color", DesignTokens.PRIMARY if is_active else DesignTokens.TEXT_SECONDARY)
	button.add_theme_color_override("font_hover_color", DesignTokens.TEXT_PRIMARY)
	button.add_theme_color_override("font_pressed_color", DesignTokens.PRIMARY)
	button.text = ""
	var stack := VBoxContainer.new()
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 6)
	button.add_child(stack)
	var icon := TextureRect.new()
	icon.texture = ArcadeIcons.texture(StringName(item["icon"]))
	icon.custom_minimum_size = Vector2(DesignTokens.NAV_ICON, DesignTokens.NAV_ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = DesignTokens.PRIMARY if is_active else DesignTokens.TEXT_SECONDARY
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(icon)
	var title := Label.new()
	title.text = tr(String(item["key"]))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", DesignTokens.NAV_LABEL)
	title.add_theme_color_override("font_color", DesignTokens.PRIMARY if is_active else DesignTokens.TEXT_SECONDARY)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(title)
	button.pressed.connect(_navigate.bind(index))
	return button


func _navigate(destination: int) -> void:
	match destination:
		0: SceneRouter.menu()
		1: SceneRouter.progression(&"dashboard")
		2: SceneRouter.shop()
		3: SceneRouter.progression(&"profile")


func _hover_style(active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#203E39") if active else Color("#252A3D")
	style.set_corner_radius_all(18)
	return style


func _focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = DesignTokens.ACCENT
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	return style

class_name ArcadeBottomNavigation
extends PanelContainer

## `route` is the stable id screens report as active; the order here is only the display order.
const DESTINATIONS: Array[Dictionary] = [
	{"key": "NAV_HOME", "icon": &"home", "route": 0},
	{"key": "NAV_COMPETITION", "icon": &"trophy", "route": 1},
	{"key": "NAV_GAMES", "icon": &"games", "route": 4},
	{"key": "NAV_SHOP", "icon": &"shop", "route": 2},
	{"key": "NAV_PROFILE", "icon": &"profile", "route": 3},
]

var active_destination: int = -1
## Lets the screen finish its own work before the tab opens; receives the navigation as a Callable.
var leave: Callable


func _ready() -> void:
	name = "BottomNavigation"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = ArenaPremiumTheme.px(ArenaPremiumTheme.NAV_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shell := StyleBoxFlat.new()
	shell.bg_color = Color("#12152E", 0.96)
	shell.border_color = Color("#3D4385")
	shell.set_border_width_all(maxi(2, ArenaPremiumTheme.px(0.9)))
	shell.set_corner_radius_all(ArenaPremiumTheme.px(20))
	shell.shadow_color = Color(ArenaPremiumTheme.PURPLE, 0.14)
	shell.shadow_size = ArenaPremiumTheme.px(5)
	shell.content_margin_left = ArenaPremiumTheme.px(6)
	shell.content_margin_right = ArenaPremiumTheme.px(6)
	shell.content_margin_top = ArenaPremiumTheme.px(5)
	shell.content_margin_bottom = ArenaPremiumTheme.px(5)
	add_theme_stylebox_override("panel", shell)
	var row := HBoxContainer.new()
	row.name = "NavigationItems"
	row.add_theme_constant_override("separation", ArenaPremiumTheme.px(4))
	add_child(row)
	for index: int in DESTINATIONS.size():
		row.add_child(_make_item(index))


func _make_item(index: int) -> Button:
	var item: Dictionary = DESTINATIONS[index]
	var button := PremiumNavigationItem.new(String(item["key"]), StringName(item["icon"]), int(item["route"]) == active_destination)
	button.pressed.connect(_navigate.bind(int(item["route"])))
	return button


func _navigate(destination: int) -> void:
	if leave.is_valid():
		leave.call(_open.bind(destination))
	else:
		_open(destination)


func _open(destination: int) -> void:
	match destination:
		0: SceneRouter.menu()
		1: SceneRouter.competition()
		2: SceneRouter.shop()
		3: SceneRouter.progression(&"profile")
		4: SceneRouter.modes()

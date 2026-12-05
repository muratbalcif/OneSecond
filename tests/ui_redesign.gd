extends RefCounted

const NAVIGATION_ROUTES: Array[String] = [
	"res://scenes/main_menu.tscn",
	"res://scenes/mode_selection.tscn",
	"res://scenes/mode_configuration.tscn",
	"res://scenes/statistics.tscn",
	"res://scenes/progression.tscn",
	"res://scenes/cosmetic_shop.tscn",
	"res://scenes/settings.tscn",
	"res://scenes/game_over.tscn",
	"res://scenes/online.tscn",
	"res://scenes/competition.tscn",
	"res://scenes/competition_leaderboards.tscn",
	"res://scenes/ranked_dashboard.tscn",
]


func run(runner: Node, check: Callable) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1080, 1920)
	runner.add_child(viewport)
	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for path: String in NAVIGATION_ROUTES:
			var page_screen := (load(path) as PackedScene).instantiate() as SafeScreen
			if path == "res://scenes/progression.tscn":
				page_screen.set("page", &"profile")
			viewport.add_child(page_screen)
			await runner.get_tree().process_frame
			await runner.get_tree().process_frame
			var spill: Array[String] = []
			_overflow(page_screen, float(viewport.size.x), spill)
			check.call(spill.is_empty(), "%s %s fits the screen width %s" % [language, path.get_file().get_basename(), spill])
			page_screen.queue_free()
			await runner.get_tree().process_frame
	TranslationServer.set_locale(locale)
	for path: String in NAVIGATION_ROUTES:
		if path in ["res://scenes/settings.tscn", "res://scenes/mode_configuration.tscn"]:
			continue # OS-31 Settings / OS-39 Mode Detail are secondary screens without the main bottom navigation.
		var screen := (load(path) as PackedScene).instantiate() as SafeScreen
		if path == "res://scenes/progression.tscn":
			screen.set("page", &"profile")
		elif path == "res://scenes/cosmetic_shop.tscn":
			screen.set("page", &"customization")
		viewport.add_child(screen)
		await runner.get_tree().process_frame
		await runner.get_tree().process_frame
		var navigation: Control = screen.find_child("BottomNavigation", true, false) as Control
		var navigation_items: HBoxContainer = navigation.get_node_or_null("NavigationItems") as HBoxContainer if navigation != null else null
		check.call(navigation_items != null and navigation_items.get_child_count() == 4,
			"%s exposes four shared mobile navigation destinations" % path.get_file().get_basename())
		screen.queue_free()
		await runner.get_tree().process_frame

	var mode_screen := (load("res://scenes/mode_selection.tscn") as PackedScene).instantiate() as SafeScreen
	viewport.add_child(mode_screen)
	await runner.get_tree().process_frame
	var grid := mode_screen.find_child("ModeGrid", true, false) as GridContainer
	check.call(grid != null and grid.columns == 1 and grid.get_child_count() == GameModeRegistry.CATALOG.size(),
		"all game modes use a full-width card list")
	mode_screen.queue_free()
	await runner.get_tree().process_frame

	var statistics := (load("res://scenes/statistics.tscn") as PackedScene).instantiate() as SafeScreen
	viewport.add_child(statistics)
	await runner.get_tree().process_frame
	await runner.get_tree().process_frame
	check.call(statistics.find_child("ArcadeBarChart", true, false) != null,
		"statistics display a data-driven arcade chart or its empty state")
	statistics.queue_free()
	await runner.get_tree().process_frame

	# Dragging over non-button chrome must still scroll; buttons keep STOP so taps stay reliable.
	var touch: bool = Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	for path: String in ["res://scenes/cosmetic_shop.tscn", "res://scenes/settings.tscn", "res://scenes/statistics.tscn"]:
		var long_page := (load(path) as PackedScene).instantiate() as SafeScreen
		if path == "res://scenes/settings.tscn":
			long_page.set("page", &"game")
		viewport.add_child(long_page)
		for frame: int in 3:
			await runner.get_tree().process_frame
		var scroll: ScrollContainer = _vertical_scroll(long_page)
		var blocked: Array[String] = []
		var grip: Control = _scroll_grip(scroll)
		for fraction: float in [0.2, 0.5, 0.8]:
			scroll.scroll_vertical = 0
			await runner.get_tree().process_frame
			var start: Vector2 = grip.get_global_rect().get_center() if grip != null \
				else scroll.get_global_rect().position + scroll.size * Vector2(0.15, fraction)
			await _drag(runner, viewport, start, start - Vector2(0, 300))
			if scroll.scroll_vertical <= 0:
				blocked.append(str(fraction))
		check.call(blocked.is_empty(),
			"%s scrolls by dragging over non-button chrome %s" % [path.get_file().get_basename(), blocked])
		long_page.queue_free()
		await runner.get_tree().process_frame
	Input.emulate_touch_from_mouse = touch
	viewport.queue_free()
	await runner.get_tree().process_frame


func _vertical_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer and (node as ScrollContainer).vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		return node as ScrollContainer
	for child: Node in node.get_children():
		var found: ScrollContainer = _vertical_scroll(child)
		if found != null:
			return found
	return null


## Prefer a label/panel inside the scroll area so the drag does not begin on a STOP button.
func _scroll_grip(node: Node) -> Control:
	if node is BaseButton:
		return null
	if node is Label or node is PanelContainer or node is TextureRect:
		var control := node as Control
		if control.is_visible_in_tree() and control.get_global_rect().size.y >= 24.0:
			return control
	for child: Node in node.get_children():
		var found: Control = _scroll_grip(child)
		if found != null:
			return found
	return null


func _drag(runner: Node, viewport: SubViewport, from: Vector2, to: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.position = from
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	viewport.push_input(down)
	await runner.get_tree().process_frame
	for step: int in range(1, 11):
		var motion := InputEventMouseMotion.new()
		motion.position = from.lerp(to, step / 10.0)
		motion.relative = (to - from) / 10.0
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		viewport.push_input(motion)
		await runner.get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.position = to
	up.button_index = MOUSE_BUTTON_LEFT
	viewport.push_input(up)
	await runner.get_tree().process_frame


## Collects visible controls that cross the left or right screen edge; side-scrolling rows are allowed to.
func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is ScrollContainer and (node as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		return
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)

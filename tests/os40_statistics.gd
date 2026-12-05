extends RefCounted

## Statistics redesign: art loads, the 2x2 grid and Classic Records bind to real profile data and follow the
## selected duration, one empty-state message, Profile tab active, EN/TR and phone/tablet sizes fit.

const STATISTICS: String = "res://scenes/statistics.tscn"
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932), Vector2i(768, 1024)]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os40-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os40-profile.json"))
	SaveService.store.onboarding_complete = true
	SaveService.store.round_duration_ms = 2000
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	var missing: Array[String] = []
	for id: String in ["stats_trophy_hero", "st_trophy", "st_play", "st_target", "st_flame", "st_bars", "st_crown",
			"st_gamepad", "st_check", "st_cross", "st_bolt", "st_stopwatch", "st_calendar", "st_clock", "st_medal",
			"st_star", "st_level", "st_reaction"]:
		if not ResourceLoader.exists("res://assets/statistics/%s.svg" % id):
			missing.append(id)
	_check.call(missing.is_empty(), "statistics hero and neon icons exist %s" % [missing])

	var empty: SafeScreen = await _mount()
	_check.call(_values(empty, "DurationStats") == ["0", "0", "0%", "0"], "empty profile shows zeros, not samples")
	_check.call(_count_text(empty, "NO_STATISTICS_YET") == 1, "the empty-state message appears once")
	var navigation := empty.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(navigation != null and navigation.active_destination == 3, "Statistics keeps Profile selected")
	_check.call(empty.find_child("ArcadeBarChart", true, false) != null and empty.find_child("DurationDetails", true, false) == null,
		"chart node exists and no empty detail strip is shown")
	empty.queue_free()
	await _runner.get_tree().process_frame

	for score: int in [6, 4]:
		var summary := RunPerformance.new()
		summary.mode_id = &"classic"
		summary.successful_rounds = score
		summary.failed_rounds = 1
		summary.longest_streak = score
		SaveService.record_score(score, 2000)
		SaveService.record_completed_run(summary, 2000, false)
	SaveService.record_score(3, 1000)
	var screen: SafeScreen = await _mount()
	_check.call(_values(screen, "DurationStats") == ["6", "2", "0%", "6"],
		"2 s grid shows best 6, two runs and streak 6 (got %s)" % [_values(screen, "DurationStats")])
	_check.call(_records(screen) == ["3", "6", "0", "0", "0"], "Classic Records show five real duration bests")
	var selector := screen.find_child("DurationSelector", true, false) as PremiumDurationSelector
	(selector._buttons[1000] as Button).pressed.emit()
	await _runner.get_tree().process_frame
	_check.call(_values(screen, "DurationStats") == ["3", "0", "0%", "0"], "choosing 1 s refreshes the duration stats")
	var highlighted := screen.find_child("Record_1000", true, false) as GradientCard
	_check.call(highlighted != null and (highlighted.find_child("Value", true, false) as Label).get_theme_color("font_color")
		== ArenaPremiumTheme.GM_MINT_LIGHT, "the selected duration's record card is highlighted")
	var lifetime := screen.find_child("LifetimeStats", true, false) as GridContainer
	_check.call(lifetime != null and lifetime.columns == 2 and lifetime.get_child_count() == 9,
		"all nine gameplay statistics stay in a two-column grid")
	screen.queue_free()
	await _runner.get_tree().process_frame

	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			var page: SafeScreen = await _mount()
			var spill: Array[String] = []
			_overflow(page, float(_view.size.x), spill)
			var scroll := page.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
			var nav := page.find_child("BottomNavigation", true, false) as Control
			if scroll.get_global_rect().end.y > nav.get_global_rect().position.y + 1.0:
				spill.append("scroll overlaps navigation")
			if not spill.is_empty():
				problems.append("%s %s %s" % [language, logical, spill])
			page.queue_free()
			await _runner.get_tree().process_frame
	_check.call(problems.is_empty(), "Statistics fits EN/TR from 360x640 to tablet above the navigation %s" % [problems])
	_view.queue_free()
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


func _mount() -> SafeScreen:
	var screen := (load(STATISTICS) as PackedScene).instantiate() as SafeScreen
	_view.add_child(screen)
	for frame: int in range(3):
		await _runner.get_tree().process_frame
	return screen


func _values(screen: Node, grid_name: String) -> Array:
	var values: Array = []
	var grid: Node = screen.find_child(grid_name, true, false)
	if grid == null:
		return values
	for tile: Node in grid.get_children():
		if tile.is_queued_for_deletion():
			continue
		values.append((tile.find_child("Value", true, false) as Label).text)
	return values


func _records(screen: Node) -> Array:
	var values: Array = []
	for card: Node in screen.find_child("ClassicRecords", true, false).get_children():
		values.append((card.find_child("Value", true, false) as Label).text)
	return values


func _count_text(node: Node, text: String) -> int:
	var count: int = 1 if node is Label and (node as Label).text == text and (node as Label).is_visible_in_tree() else 0
	for child: Node in node.get_children():
		count += _count_text(child, text)
	return count


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is ScrollContainer and (node as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		return
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)

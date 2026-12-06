extends RefCounted

## Achievements redesign: real counts in the summary, one distinct badge per achievement, rarity colours,
## unlocked (check + glow) vs locked (lock, muted) cards, working state/rarity/category filters, detail view,
## Profile tab selected, EN/TR text, and 360x640..tablet layouts without horizontal spill.

const Capture = preload("res://tests/achievements_capture.gd")
const PROGRESSION: String = "res://scenes/progression.tscn"
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(768, 1024)]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_progression: PlayerProgression = ProgressionService.progression
	var saved_locale: String = TranslationServer.get_locale()
	var saved_motion: bool = SettingsService.reduced_motion
	DirAccess.remove_absolute(directory.path_join("os44-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os44-profile.json"))
	SaveService.store.onboarding_complete = true
	ProgressionService.progression = PlayerProgression.new(Capture.SAMPLE.duplicate(true))
	SettingsService.reduced_motion = true
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_badges()
	await _screen()
	await _filters()
	await _layouts()
	_view.queue_free()
	SettingsService.reduced_motion = saved_motion
	TranslationServer.set_locale(saved_locale)
	ProgressionService.progression = saved_progression
	SaveService.store = saved_store


func _badges() -> void:
	var missing: Array[String] = []
	var seen: Dictionary = {}
	for item: Dictionary in ProgressionService.progression.achievements():
		var path: String = "res://assets/achievements/%s.svg" % String(item["id"]).to_lower()
		var texture: Texture2D = AchievementCard.badge_texture(item)
		if texture == null:
			missing.append(item["id"])
			continue
		seen[FileAccess.get_md5(path)] = true
	_check.call(missing.is_empty() and seen.size() == 50, "all 50 achievements have their own badge art %s" % [missing])
	_check.call(AchievementCard.tone("common") == Color("#A8B2CC") and AchievementCard.tone("rare") == Color("#38BDF8")
		and AchievementCard.tone("epic") == Color("#C084FC") and AchievementCard.tone("legendary") == Color("#FFD166"),
		"rarity colours follow the spec")


func _screen() -> void:
	var screen: Control = await _mount(func(_s: Node) -> void: pass)
	var definitions: Array[Dictionary] = ProgressionService.progression.achievements()
	var unlocked: int = definitions.filter(func(item: Dictionary) -> bool: return int(item["unlocked_at"]) > 0).size()
	_check.call(unlocked == 11 and _text(screen, "UnlockedCount") == "11 / 50"
		and _text(screen, "CompletionCaption") == tr("PROG_ACHIEVEMENT_COUNT") % [11, 50, 22],
		"summary shows the player's real unlocked count and percentage")
	_check.call(screen.find_child("TrophyStage", true, false) != null
		and screen.find_child("SummaryBadge", true, false) != null, "trophy hero and summary badge")
	var first := screen.find_child("Achievement_ACH_001", true, false) as AchievementCard
	_check.call(first != null and first.find_child("Done", true, false) != null and first.find_child("Locked", true, false) == null,
		"unlocked card shows the green check")
	var locked := screen.find_child("Achievement_ACH_005", true, false) as AchievementCard
	_check.call(locked != null and locked.find_child("Locked", true, false) != null
		and _text(locked, "Counter") == "62 / 100", "locked card shows a lock and real progress")
	var glyph := locked.find_child("Glyph", true, false) as TextureRect
	_check.call(glyph.texture != null and glyph.modulate == AchievementCard.LOCKED_INK, "locked badge stays recognisable but muted")
	var nav := screen.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(nav != null and nav.active_destination == 3, "Achievements keeps Profile selected")
	var hit := first.find_child("Hit", true, false) as Button
	hit.pressed.emit()
	for frame: int in range(3):
		await _runner.get_tree().process_frame
	var detail: Node = screen.find_child("Achievement_ACH_001", true, false)
	_check.call(detail != null and detail.find_child("UnlockDate", true, false) != null
		and screen.find_child("BackToList", true, false) != null, "tapping a card opens its detail with the unlock date")
	screen.call("handle_back")
	for frame: int in range(3):
		await _runner.get_tree().process_frame
	_check.call(screen.find_child("AchievementSummary", true, false) != null, "back returns to the list")
	screen.queue_free()
	await _runner.get_tree().process_frame


func _filters() -> void:
	var screen: Control = await _mount(func(_s: Node) -> void: pass)
	_press(screen, "StateFilters", 1)
	await _runner.get_tree().process_frame
	_check.call(_cards(screen).all(func(card: Node) -> bool: return bool(card.get_meta("unlocked"))) and _cards(screen).size() == 10,
		"Unlocked filter lists only unlocked achievements (first page)")
	_press(screen, "RarityFilters", 3)
	await _runner.get_tree().process_frame
	var names: Array = _cards(screen).map(func(card: Node) -> String: return String(card.name))
	_check.call(names == ["Achievement_ACH_004"], "Unlocked + Epic narrows to the real match %s" % [names])
	_press(screen, "StateFilters", 0)
	_press(screen, "RarityFilters", 0)
	_press(screen, "CategoryFilters", 10)
	await _runner.get_tree().process_frame
	_check.call(_cards(screen).size() == 5 and screen.find_child("Pager", true, false) == null,
		"category filter shows its five tiers on one page")
	screen.queue_free()
	await _runner.get_tree().process_frame


func _layouts() -> void:
	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			var page: Control = await _mount(func(_s: Node) -> void: pass)
			var spill: Array[String] = []
			for card: Node in _cards(page):
				_overflow(card, float(_view.size.x), spill)
			var summary := page.find_child("AchievementSummary", true, false) as Control
			_overflow(summary, float(_view.size.x), spill)
			for key: String in ["PROG_ACHIEVEMENTS", "PROG_ALL_STATES", "PROG_RARITY_LEGENDARY", "PROG_CATEGORY_FIRST_STEPS"]:
				if tr(key) == key:
					spill.append("missing " + key)
			if not spill.is_empty():
				problems.append("%s %s %s" % [language, logical, spill])
			page.queue_free()
			await _runner.get_tree().process_frame
	TranslationServer.set_locale("en")
	_check.call(problems.is_empty(), "Achievements fit EN/TR from 360x640 to tablet %s" % [problems])


func _mount(setup: Callable) -> Control:
	var screen := (load(PROGRESSION) as PackedScene).instantiate() as Control
	screen.set("page", &"achievements")
	setup.call(screen)
	_view.add_child(screen)
	for frame: int in range(4):
		await _runner.get_tree().process_frame
	return screen


func _press(screen: Node, strip: String, index: int) -> void:
	var chip := screen.find_child(strip, true, false).find_child("Chip_%d" % index, true, false) as Button
	chip.pressed.emit()


func _cards(screen: Node) -> Array:
	var list: Node = screen.find_child("AchievementList", true, false)
	return list.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion()) if list != null else []


func _text(node: Node, node_name: String) -> String:
	var label := node.find_child(node_name, true, false) as Label
	return label.text if label != null else ""


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)

extends RefCounted

## OS-39 Game Modes, Mode Detail and Pause redesign: art loads, cards map to the right mode and real records,
## detail rules / duration / statistics per mode, no Change Mode and no bottom navigation on the detail screen,
## Play persists the duration and ignores double taps, the pause modal freezes the round, Resume counts 3-2-1,
## Restart and Main Menu still confirm, Sound / Vibration persist, EN/TR and responsive layouts fit.

const MODES: String = "res://scenes/mode_selection.tscn"
const DETAIL: String = "res://scenes/mode_configuration.tscn"
const GAMEPLAY: String = "res://scenes/gameplay.tscn"
const MENU: String = "res://scenes/main_menu.tscn"
const ORDER: Array[StringName] = [&"classic", &"survival", &"marathon", &"zen", &"extreme", &"category_master"]
## Logical phone sizes from the spec plus a tablet; the canvas is 1080 wide (expand aspect).
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(360, 800), Vector2i(390, 844), Vector2i(393, 852),
	Vector2i(412, 915), Vector2i(430, 932), Vector2i(768, 1024)]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_locale: String = TranslationServer.get_locale()
	var saved_motion: bool = SettingsService.reduced_motion
	DirAccess.remove_absolute(directory.path_join("os39-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os39-profile.json"))
	SaveService.store.onboarding_complete = true
	SaveService.store.round_duration_ms = 2000
	_seed()
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_assets()
	await _mode_list()
	await _details()
	await _turkish()
	await _responsive()
	await _reduced_motion()
	_view.queue_free()
	await _routes()
	await _play_and_pause()
	SettingsService.set_reduced_motion(saved_motion)
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store


## Real rows through the store API: Classic 24/18/9 at 2 s, Extreme 37 at 1 s. Nothing else is recorded.
func _seed() -> void:
	for score: int in [24, 18, 9]:
		SaveService.store.record_mode(&"classic", 2000, &"", score)
		var summary := RunPerformance.new()
		summary.mode_id = &"classic"
		summary.successful_rounds = score
		summary.failed_rounds = 1
		SaveService.store.record_run(summary, 2000, false)
	SaveService.store.record_mode(&"extreme", 1000, &"", 37)


func _assets() -> void:
	var missing: Array[String] = []
	var heroes: Dictionary[Texture2D, bool] = {}
	for mode: StringName in ORDER:
		var icon: Texture2D = ArenaPremiumTheme.gm_texture("icon_" + String(mode))
		var hero: Texture2D = ArenaPremiumTheme.gm_texture("hero_" + String(mode))
		if icon == null or icon.get_width() < 256 or hero == null or hero.get_width() < 768 or hero.get_height() < 512:
			missing.append(String(mode))
		else:
			heroes[hero] = true
	for glyph: String in ["rule_heart", "rule_infinity", "rule_chart", "rule_trophy", "rule_stopwatch",
			"rule_no_deadline", "rule_target", "rule_lotus", "rule_bolt", "rule_level", "rule_one_mistake",
			"rule_category", "rule_star", "rule_gamepad", "chevron_right", "back_arrow", "play_solid",
			"arena_neon_background"]:
		if ArenaPremiumTheme.gm_texture(glyph) == null:
			missing.append(glyph)
	_check.call(missing.is_empty() and heroes.size() == ORDER.size(),
		"six mode icons (256) and six distinct heroes (768x512+) plus glyphs load %s" % [missing])


func _mode_list() -> void:
	var screen: SafeScreen = await _mount(MODES)
	var grid := screen.find_child("ModeGrid", true, false) as GridContainer
	var cards: Array[PremiumGameModeCard] = []
	for child: Node in grid.get_children():
		if child is PremiumGameModeCard:
			cards.append(child)
	var order: Array[StringName] = []
	for card: PremiumGameModeCard in cards:
		order.append(card.mode_id)
	_check.call(grid.columns == 1 and order == ORDER, "Game Modes lists six premium cards in catalog order")
	var routed: bool = true
	for card: PremiumGameModeCard in cards:
		routed = routed and card.chosen.is_connected(SceneRouter.configure_mode) and card.hit != null \
			and card.hit.text == String(GameModeRegistry.by_id(card.mode_id).name_key) \
			and card.icon_texture == ArenaPremiumTheme.gm_texture(PremiumGameModeCard.ICONS.get(card.mode_id, "icon_" + String(card.mode_id)))
	_check.call(routed, "each card opens its own mode detail and shows its own icon")
	var classic: PremiumGameModeCard = cards[0]
	var zen: PremiumGameModeCard = cards[3]
	var extreme: PremiumGameModeCard = cards[4]
	var classic_best := classic.find_child("Best", true, false) as Label
	var extreme_best := extreme.find_child("Best", true, false) as Label
	var zen_note := zen.find_child("Best", true, false) as Label
	_check.call(classic_best != null and classic_best.text == "Best: 24" and extreme_best != null
		and extreme_best.text == "Best: 37" and cards[1].find_child("Best", true, false).text == "Best: 0",
		"cards show the real best score for the preferred duration (0 when never played)")
	_check.call(zen.is_practice and not zen.supports_record and zen_note != null and zen_note.text == "MODE_PRACTICE_TAG",
		"Zen shows a Practice footer instead of a best score")
	_check.call(cards.filter(func(card: PremiumGameModeCard) -> bool: return card.selected).map(
		func(card: PremiumGameModeCard) -> StringName: return card.mode_id) == [SaveService.store.preferred_mode()],
		"only the mode Home plays is marked selected")
	_check.call(classic.accent == Color("#FCD34D") and cards[1].accent == Color("#F43F6B")
		and cards[2].accent == Color("#329DFF") and zen.accent == Color("#25E8B5") and extreme.accent == Color("#FF9F43")
		and cards[5].accent == Color("#A855F7"), "per-mode accent colours follow the spec")
	var navigation := screen.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(navigation != null and navigation.active_destination == 4,
		"Game Modes keeps the bottom navigation with Games active")
	_check.call(screen.find_child("BackButton", true, false) is Button, "Game Modes has a circular back button")
	screen.queue_free()
	await _runner.get_tree().process_frame


func _details() -> void:
	var expected: Dictionary[StringName, Array] = {
		&"classic": ["One Mistake", "Endless", "High Score"],
		&"survival": ["3 Lives", "Endless", "High Score"],
		&"marathon": ["60 Seconds", "Timed Run", "High Score"],
		&"zen": ["No Deadline", "Practice", "Relaxed"],
		&"extreme": ["1 Second", "Level 5 Start", "High Score"],
		&"category_master": ["Selected Category", "One Mistake", "Mastery"],
	}
	for mode: StringName in ORDER:
		var screen: SafeScreen = await _mount(DETAIL, mode)
		var hero := screen.find_child("HeroArt", true, false) as TextureRect
		_check.call(hero != null and hero.texture == ArenaPremiumTheme.gm_texture("hero_" + String(mode)),
			"%s detail shows its own hero art" % mode)
		_check.call(_find_text(screen, "CHANGE_MODE") == null and screen.find_child("BottomNavigation", true, false) == null,
			"%s detail has no Change Mode button and no bottom navigation" % mode)
		_check.call(_rule_texts(screen) == expected[mode], "%s rule cards read %s (got %s)" % [mode, expected[mode], _rule_texts(screen)])
		var selector := screen.find_child("DurationSelector", true, false)
		var fixed := screen.find_child("FixedDuration", true, false) as Button
		match mode:
			&"zen":
				_check.call(selector == null and fixed == null and _find_text(screen, "GM_ROUND_DURATION") == null,
					"Zen hides the round duration")
			&"extreme":
				_check.call(selector == null and fixed != null and fixed.text == "DURATION_ONE_SECOND"
					and fixed.button_pressed, "Extreme shows only the fixed 1 s option")
			_:
				_check.call(selector is PremiumDurationSelector and (selector as DurationSelector).selected_ms == 2000
					and (selector as HBoxContainer).get_child_count() == 5, "%s offers five durations, preference selected" % mode)
		var best := screen.find_child("StatBest", true, false) as Label
		var games := screen.find_child("StatGames", true, false) as Label
		var average := screen.find_child("StatAverage", true, false) as Label
		var stats: Array[String] = [best.text, games.text, average.text]
		var wanted: Array[String] = ["0", "0", "0"]
		match mode:
			&"classic":
				wanted = ["24", "3", "17"]
			&"extreme":
				wanted = ["37", "0", "0"]
			&"zen":
				wanted = ["—", "0", "0"]
		_check.call(stats == wanted, "%s statistics are real profile values %s (got %s)" % [mode, wanted, stats])
		var play := _find_text(screen, "ACTION_PLAY") as Button
		_check.call(play != null and not play.disabled and play.size.y >= ArenaPremiumTheme.px(60),
			"%s Play button is enabled and at least 60 px tall" % mode)
		screen.queue_free()
		await _runner.get_tree().process_frame
	var classic: SafeScreen = await _mount(DETAIL, &"classic")
	var selector := classic.find_child("DurationSelector", true, false) as PremiumDurationSelector
	(selector._buttons[3000] as Button).pressed.emit()
	var best := classic.find_child("StatBest", true, false) as Label
	_check.call(selector.selected_ms == 3000 and best.text == "0" and SaveService.store.round_duration_ms == 2000,
		"choosing 3 s refreshes the stats for that duration and saves nothing until Play")
	classic.queue_free()
	await _runner.get_tree().process_frame


func _turkish() -> void:
	TranslationServer.set_locale("tr")
	var screen: SafeScreen = await _mount(DETAIL, &"survival")
	_check.call(_rule_texts(screen) == ["3 Can", "Sonsuz", "Yüksek Skor"] and tr("GM_ROUND_DURATION") == "Tur Süresi"
		and tr("GM_BEST_SCORE") == "En İyi Skor" and tr("GM_GAMES") == "Oyunlar" and tr("GM_AVG_SCORE") == "Ortalama Skor",
		"Turkish detail strings")
	screen.queue_free()
	_check.call(tr("GM_GAME_PAUSED") == "Oyun Duraklatıldı" and tr("GM_RESUME") == "Devam Et"
		and tr("GM_RESTART") == "Yeniden Başlat" and tr("GM_MAIN_MENU") == "Ana Menü" and tr("ACTION_PLAY") == "Oyna"
		and tr("HOME_GAME_MODES") == "Oyun Modları", "Turkish pause and list strings")
	TranslationServer.set_locale("en")
	await _runner.get_tree().process_frame


func _responsive() -> void:
	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			var routes: Array = [[MODES, &""]]
			for mode: StringName in ORDER:
				routes.append([DETAIL, mode])
			for route: Array in routes:
				var screen: SafeScreen = await _mount(route[0], route[1])
				var spill: Array[String] = []
				_overflow(screen, float(_view.size.x), spill)
				if route[0] == MODES:
					await _list_fits(screen, spill)
				var play := _find_text(screen, "ACTION_PLAY") as Control
				if play != null and play.get_global_rect().end.y > _view.size.y + 1:
					spill.append("Play below the screen")
				if not spill.is_empty():
					problems.append("%s %s %s %s" % [language, logical, String(route[1]) if route[1] != &"" else "modes", spill])
				screen.queue_free()
				await _runner.get_tree().process_frame
	_view.size = Vector2i(1080, 2337)
	TranslationServer.set_locale("en")
	_check.call(problems.is_empty(), "Game Modes and six details fit EN/TR at 360x640 to tablet %s" % [problems])


## Equal cards, texts inside them, and everything reachable above the bottom navigation.
func _list_fits(screen: SafeScreen, spill: Array[String]) -> void:
	var grid := screen.find_child("ModeGrid", true, false) as GridContainer
	for card: Node in grid.get_children():
		if absf((card as Control).size.y - ArenaPremiumTheme.px(PremiumGameModeCard.HEIGHT)) > 1.0:
			spill.append("%s height %d" % [card.get("mode_id"), (card as Control).size.y])
		var title := card.find_child("Title", true, false) as Label
		if title.get_theme_font("font").get_string_size(tr(title.text), HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x > title.size.x + 1.0:
			spill.append("%s title cut" % card.get("mode_id"))
	var nav: Rect2 = (screen.get("_navigation") as Control).get_global_rect()
	for item: Node in screen.find_child("NavigationItems", true, false).get_children():
		var caption := item.get("_title") as Label
		if caption.get_theme_font("font").get_string_size(tr(caption.text), HORIZONTAL_ALIGNMENT_LEFT, -1, caption.get_theme_font_size("font_size")).x > caption.size.x + 1.0:
			spill.append("navigation label %s cut" % caption.text)
	var library := screen.find_child("Library", true, false) as Control
	(grid.get_parent().get_parent() as ScrollContainer).scroll_vertical = 100000
	await _runner.get_tree().process_frame
	await _runner.get_tree().process_frame
	if library.get_global_rect().end.y > nav.position.y:
		spill.append("list end under the navigation")


## Every card really opens its own configuration screen.
func _routes() -> void:
	for mode: StringName in ORDER:
		SceneRouter.modes()
		await _wait(MODES)
		for card: Node in _runner.get_tree().current_scene.find_child("ModeGrid", true, false).get_children():
			if card.get("mode_id") == mode:
				(card as PremiumGameModeCard).hit.pressed.emit()
				break
		_check.call(await _wait(DETAIL) and _runner.get_tree().current_scene.get("mode_id") == mode, "%s card opens its settings" % mode)


func _reduced_motion() -> void:
	SettingsService.set_reduced_motion(true)
	var still: SafeScreen = await _mount(DETAIL, &"zen")
	var hero_still := still.find_child("ModeHero", true, false) as PremiumModeHero
	var static_hero: bool = not hero_still.is_floating()
	still.queue_free()
	SettingsService.set_reduced_motion(false)
	var moving: SafeScreen = await _mount(DETAIL, &"zen")
	var hero_moving := moving.find_child("ModeHero", true, false) as PremiumModeHero
	_check.call(static_hero and hero_moving.is_floating(), "hero floats, and stays still with reduced motion")
	moving.queue_free()
	await _runner.get_tree().process_frame


## Real navigation: detail -> Play -> gameplay -> pause modal -> resume countdown / settings / restart / menu.
func _play_and_pause() -> void:
	var tree: SceneTree = _runner.get_tree()
	SettingsService.set_reduced_motion(true)
	SceneRouter.configure_mode(&"classic")
	if not await _wait(DETAIL):
		_check.call(false, "classic detail opens through SceneRouter")
		return
	var detail: Node = tree.current_scene
	var selector := detail.find_child("DurationSelector", true, false) as PremiumDurationSelector
	(selector._buttons[4000] as Button).pressed.emit()
	var play := _find_text(detail, "ACTION_PLAY") as Button
	play.pressed.emit()
	play.pressed.emit()
	_check.call(play.disabled and detail.get("_starting") == true, "Play ignores a second tap while starting")
	if not await _wait(GAMEPLAY):
		_check.call(false, "Play opens gameplay")
		return
	var gameplay: Node = tree.current_scene
	var controller := gameplay.get("controller") as GameController
	_check.call(SaveService.store.round_duration_ms == 4000 and controller.configuration.duration_ms == 4000
		and controller.configuration.mode_id == &"classic", "Play persists the chosen duration and starts Classic with it")
	for frame: int in range(4):
		await tree.process_frame
	controller.pause_round()
	await tree.process_frame
	var overlay := gameplay.get("pause_overlay") as PauseOverlay
	var subtitle := overlay.find_child("Subtitle", true, false) as Label
	_check.call(overlay.visible and overlay.get_parent() == gameplay and overlay.size == (gameplay as Control).size
		and overlay.mouse_filter == Control.MOUSE_FILTER_STOP, "pause modal covers the whole screen and blocks input")
	_check.call(subtitle.text.begins_with("Classic") and subtitle.text.contains("Level"),
		"pause modal shows the mode and level line (%s)" % subtitle.text)
	_check.call(not controller.round.mini_game.visible, "paused round content is hidden")
	var frozen: int = controller.round.timer.remaining_ms()
	overlay.resume_button.pressed.emit()
	await tree.create_timer(1.2).timeout
	_check.call(overlay.is_counting() and controller.session.phase == GameState.Phase.PAUSED
		and controller.round.timer.remaining_ms() == frozen, "resume countdown keeps the round paused and the timer frozen")
	gameplay.call("handle_back")
	_check.call(not overlay.is_counting() and overlay.find_child("PauseModal", true, false).visible
		and controller.session.phase == GameState.Phase.PAUSED, "Back during the countdown returns to the modal")
	overlay.resume_button.pressed.emit()
	await overlay.resume_requested
	_check.call(controller.session.phase in [GameState.Phase.COUNTDOWN, GameState.Phase.PLAYING] and not overlay.visible,
		"after 3-2-1 the round resumes and the modal closes")

	controller.pause_round()
	await tree.process_frame
	var sound: bool = SaveService.store.sound
	overlay.sound_row.toggled.emit(not sound)
	overlay.sound_row.set_value(not sound)
	var haptics: bool = SaveService.store.haptics
	overlay.haptics_row.toggled.emit(not haptics)
	var reloaded := SaveStore.new(SaveService.store._path)
	_check.call(reloaded.load_data() == OK and reloaded.sound == not sound and reloaded.haptics == not haptics
		and overlay.sound_row.toggle.on == not sound, "Sound and Vibration rows change and persist the settings")
	SettingsService.set_sound(sound)
	SettingsService.set_haptics(haptics)

	overlay.restart_button.pressed.emit()
	_check.call(overlay.has_confirmation(), "Restart still asks for confirmation")
	overlay.confirm_button.pressed.emit()
	var restarted: bool = false
	for frame: int in range(30):
		await tree.process_frame
		if tree.current_scene != gameplay and tree.current_scene != null and tree.current_scene.scene_file_path == GAMEPLAY:
			restarted = true
			break
	_check.call(restarted, "confirmed Restart starts a fresh run")
	if not restarted:
		return
	gameplay = tree.current_scene
	controller = gameplay.get("controller") as GameController
	for frame: int in range(4):
		await tree.process_frame
	controller.pause_round()
	await tree.process_frame
	overlay = gameplay.get("pause_overlay") as PauseOverlay
	overlay.menu_button.pressed.emit()
	_check.call(overlay.has_confirmation(), "Main Menu still asks for confirmation")
	overlay.confirm_button.pressed.emit()
	_check.call(await _wait(MENU), "confirmed Main Menu leaves the run")
	SettingsService.set_reduced_motion(false)


func _mount(path: String, mode: StringName = &"") -> SafeScreen:
	var screen := (load(path) as PackedScene).instantiate() as SafeScreen
	if mode != &"":
		screen.set("mode_id", mode)
	_view.add_child(screen)
	for frame: int in range(3):
		await _runner.get_tree().process_frame
	return screen


func _wait(path: String) -> bool:
	for frame: int in range(30):
		var scene: Node = _runner.get_tree().current_scene
		if scene != null and scene.scene_file_path == path:
			await _runner.get_tree().process_frame
			return true
		await _runner.get_tree().process_frame
	return false


func _rule_texts(screen: Node) -> Array:
	var texts: Array = []
	var rules: Node = screen.find_child("Rules", true, false)
	if rules == null:
		return texts
	for card: Node in rules.get_children():
		for label: Node in card.find_children("*", "Label", true, false):
			texts.append(tr((label as Label).text))
	return texts


func _find_text(parent: Node, key: String) -> Node:
	if (parent is Button or parent is Label) and parent.get("text") == key:
		return parent
	for child: Node in parent.get_children():
		var found: Node = _find_text(child, key)
		if found != null:
			return found
	return null


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is ScrollContainer and (node as ScrollContainer).horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		return
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)

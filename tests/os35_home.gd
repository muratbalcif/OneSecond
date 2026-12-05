extends RefCounted

## OS-35 premium Home: real data binding (level, XP, wallet, daily challenge, personal best, streak), navigation,
## duplicate-tap guard, offline/guest/authenticated states, banner reservation, EN/TR, layout and assets.
## Uses a throwaway save and in-memory progression; the player's own profile is never touched.

const MENU: String = "res://scenes/main_menu.tscn"
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932)]
const PLAYER: Dictionary = {"id": "test-player", "username": "tester", "displayName": "Tester", "accountState": "linked"}

var _check: Callable
var _runner: Node
var _view: SubViewport
var _directory: String


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	_directory = directory
	var saved_store: SaveStore = SaveService.store
	var saved_progression: PlayerProgression = ProgressionService.progression
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_state: int = OnlineService.state
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os35-home.json"))
	SaveService.store = SaveStore.new(directory.path_join("os35-home.json"))
	SaveService.store.onboarding_complete = true
	OnlineService.player = {}
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_rules()
	_assets()
	_localization()
	await _bindings()
	await _states()
	await _layout()
	await _routing()
	_view.queue_free()
	OnlineService.player = saved_player
	OnlineService.state = saved_state
	TranslationServer.set_locale(saved_locale)
	ProgressionService.progression = saved_progression
	SaveService.store = saved_store


func _progress(xp: int, streak: int) -> void:
	ProgressionService.progression = PlayerProgression.new({"profile": {"display_name": "", "total_xp": xp,
		"current_daily_streak": streak}})


func _rules() -> void:
	_check.call(HomeView.streak_flames(0) == {"count": 3, "lit": 0, "next": 3}, "zero streak shows three unlit flames toward 3 days")
	_check.call(HomeView.streak_flames(3) == {"count": 7, "lit": 3, "next": 7}, "a 3-day streak lights 3 of 7 flames")
	_check.call(HomeView.streak_flames(9) == {"count": 7, "lit": 4, "next": 14}, "long milestones fill proportionally")
	_check.call(HomeView.streak_flames(150) == {"count": 7, "lit": 7, "next": -1}, "past the last milestone every flame is lit")
	var challenge := DailyChallenge.new("2026-12-05", 1000, true)
	_check.call(HomeView.daily_state({}, challenge)["state"] == &"available", "no attempt today is Available")
	_check.call(HomeView.daily_state({"daily_challenges": {challenge.id: 640}}, challenge)["state"] == &"in_progress"
		and HomeView.daily_state({"daily_challenges": {challenge.id: 640}}, challenge)["best"] == 640, "an attempt today shows its best score")
	var done: Dictionary = HomeView.daily_state({"reward_ledger": {"daily:2026-12-05:completion": true}}, challenge)
	_check.call(done["state"] == &"completed" and done["earned"] == done["required"], "a completed challenge fills its progress")
	var configuration: RunConfiguration = SceneRouter.preferred_configuration()
	_check.call(HomeView.personal_best(configuration)["score"] == 0, "new player has no personal best")
	SaveService.store.record_mode(configuration.mode_id, configuration.duration_ms, configuration.selected_category, 1420)
	SaveService.store.record_mode(&"survival", configuration.duration_ms, &"", 9999)
	var best: Dictionary = HomeView.personal_best(configuration)
	_check.call(best["score"] == 1420 and best["eligible"], "personal best reads the selected mode and duration only")
	var other_duration := RunConfiguration.new(2000 if configuration.duration_ms != 2000 else 1000, false, false, false,
		configuration.mode_id, configuration.selected_category)
	_check.call(HomeView.personal_best(other_duration)["score"] != 1420, "a different duration keeps its own record")


func _assets() -> void:
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.HOME_ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 16:
			missing.append(id)
	_check.call(missing.is_empty(), "every OS-35 Home illustration loads %s" % [missing])


func _localization() -> void:
	var keys: Dictionary = {}
	var pattern := RegEx.new()
	pattern.compile("\"(OS35_[A-Z0-9_]+)\"")
	for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string("res://ui/home/home_view.gd")):
		keys[found.get_string(1)] = true
	for key: String in ["MENU_TAGLINE", "ACTION_PLAY", "HOME_GAME_MODES", "PROG_MISSIONS", "HOME_DAILY", "HOME_DAILY_DESC"]:
		keys[key] = true
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				missing.append(key)
		_check.call(missing.is_empty() and keys.size() >= 15, "%s translates all %d Home strings %s" % [language, keys.size(), missing])
	TranslationServer.set_locale("tr")
	_check.call(TranslationServer.translate("MENU_TAGLINE") == "Hızlı Refleks Oyunları" and TranslationServer.translate("OS35_DAYS") % 3 == "3 Gün"
		and TranslationServer.translate("OS35_PERSONAL_BEST") == "Kişisel Rekor", "Turkish Home copy matches the spec")
	TranslationServer.set_locale("en")
	_check.call(TranslationServer.translate("OS35_DAY") % 1 == "1 Day" and TranslationServer.translate("OS35_DAYS") % 3 == "3 Days",
		"English day count is pluralised")


func _open() -> Control:
	var screen := (load(MENU) as PackedScene).instantiate() as Control
	_view.add_child(screen)
	await _frames(6)
	return screen


func _text(screen: Node, node_name: String) -> String:
	var label := screen.find_child(node_name, true, false) as Label
	return label.text if label != null else ""


func _bindings() -> void:
	_progress(145, 3)
	var screen: Control = await _open()
	var level: Dictionary = ProgressionService.progression.level_progress()
	_check.call(_text(screen, "Level") == TranslationServer.translate("HOME_LEVEL") % level["level"]
		and _text(screen, "Xp") == TranslationServer.translate("HOME_XP") % [level["earned"], level["required"]],
		"header shows the current level and XP inside it (%s)" % _text(screen, "Xp"))
	var bar := screen.find_child("XpBar", true, false) as PremiumProgressBar
	_check.call(bar != null and int(bar.max_value) == int(level["required"]) and int(bar.value) == int(level["earned"]),
		"XP bar measures progress within the current level")
	var wallet := screen.find_child("WalletPill", true, false) as PremiumWalletPill
	_check.call(wallet != null and wallet.amount.text.contains(WalletChip.grouped(CosmeticService.wallet_balance())), "wallet shows the real balance")
	var face := screen.find_child("AvatarArt", true, false) as TextureRect
	_check.call(face != null and face.texture != null, "avatar renders the equipped avatar")
	var best: Node = screen.find_child("PersonalBest", true, false)
	_check.call(_text(best, "Value") == "1,420", "Personal Best card shows the stored record")
	var streak: Node = screen.find_child("DailyStreak", true, false)
	var flames: Node = streak.find_child("Flames", true, false)
	var lit: int = flames.find_children("Flame*_lit", "", false, false).size()
	_check.call(_text(streak, "Value") == "3 Days" and lit == 3 and flames.get_child_count() == 7,
		"Daily Streak shows the real streak and matching flames")
	_check.call(_text(screen.find_child("DailyChallenge", true, false), "DailyCount") == "0 / 1", "daily progress starts empty")
	screen.free()
	_progress(0, 0)
	SaveService.store = SaveStore.new(_directory.path_join("os35-new.json"))
	SaveService.store.onboarding_complete = true
	screen = await _open()
	_check.call(_text(screen.find_child("PersonalBest", true, false), "Value") == "—"
		and _text(screen.find_child("PersonalBest", true, false), "Caption") == TranslationServer.translate("OS35_NO_RECORD"),
		"new player sees an empty record instead of 0")
	_check.call(_text(screen.find_child("DailyStreak", true, false), "Value") == "0 Days", "new player streak is 0 days")
	screen.free()
	_progress(145, 3)
	var today: String = ProgressionClock.day(ProgressionService.clock.now())
	ProgressionService.progression.data["reward_ledger"]["daily:%s:completion" % today] = true
	var before: Dictionary = ProgressionService.progression.data.duplicate(true)
	var balance: int = CosmeticService.wallet_balance()
	screen = await _open()
	_check.call(_text(screen.find_child("DailyChallenge", true, false), "DailyCount") == "1 / 1"
		and _text(screen.find_child("DailyChallenge", true, false), "Status") == "OS35_DAILY_DONE", "completed daily challenge shows as done")
	_check.call(ProgressionService.progression.data == before and CosmeticService.wallet_balance() == balance,
		"opening Home grants nothing and changes no progress")
	screen.free()


func _states() -> void:
	_progress(145, 3)
	OnlineService.player = {}
	OnlineService.state = OnlineService.State.ONLINE
	var guest: Control = await _open()
	_check.call(guest.find_child("Play", true, false) != null and guest.find_child("OfflinePill", true, false) == null,
		"guest Home keeps every card and is not marked offline")
	guest.free()
	OnlineService.player = PLAYER.duplicate()
	var signed: Control = await _open()
	_check.call(signed.find_child("Level", true, false) != null and signed.find_child("DailyChallenge", true, false) != null,
		"authenticated Home renders")
	signed.free()
	OnlineService.state = OnlineService.State.DEGRADED
	var offline: Control = await _open()
	var play := offline.find_child("Play", true, false) as Button
	_check.call(play != null and not play.disabled and (offline.find_child("OfflinePill", true, false) != null or not OnlineService.configured()),
		"offline Home keeps local play available")
	offline.free()
	OnlineService.state = OnlineService.State.ONLINE
	OnlineService.player = {}
	var banner: Control = await _open()
	var nav_before: float = (banner.get("_navigation") as Control).get_global_rect().position.y
	banner.call("_on_banner_reservation_changed", ArenaPremiumTheme.px(50))
	await _frames(4)
	var scroll := banner.find_child("HomeScroll", true, false) as Control
	var nav: Control = banner.get("_navigation")
	_check.call(nav.get_global_rect().position.y < nav_before and scroll.get_global_rect().end.y <= nav.get_global_rect().position.y + 1.0,
		"a banner reservation shrinks Home above the navigation, never over it")
	banner.call("_on_banner_reservation_changed", 0)
	await _frames(4)
	_check.call(absf(nav.get_global_rect().position.y - nav_before) < 1.0, "Remove Ads (no reservation) collapses the banner area")
	banner.free()


func _layout() -> void:
	_progress(145, 3)
	var problems: Array[String] = []
	for physical: Vector2i in SIZES:
		_view.size = Vector2i(1080, roundi(1080.0 * physical.y / physical.x))
		for language: String in ["en", "tr"]:
			TranslationServer.set_locale(language)
			var screen: Control = await _open()
			await _frames(3)
			var tag: String = "%s %dx%d" % [language, physical.x, physical.y]
			for node: Node in screen.find_children("*", "Button", true, false):
				var button := node as Button
				if not button.is_visible_in_tree():
					continue
				var rect: Rect2 = button.get_global_rect()
				if rect.end.x > _view.size.x + 1.0 or rect.position.x < -1.0:
					problems.append("%s %s overflows" % [tag, node.name])
				elif rect.end.y <= _view.size.y and minf(rect.size.x, rect.size.y) < ArenaPremiumTheme.px(43.5):
					problems.append("%s %s %s" % [tag, node.name, rect.size])
			var modes := screen.find_child("GameModes", true, false) as Control
			var missions := screen.find_child("Missions", true, false) as Control
			if absf(modes.size.x - missions.size.x) > 2.0 or absf(modes.size.y - missions.size.y) > 2.0:
				problems.append("%s feature cards differ" % tag)
			var best := screen.find_child("PersonalBest", true, false) as Control
			var streak := screen.find_child("DailyStreak", true, false) as Control
			if absf(best.size.x - streak.size.x) > 2.0:
				problems.append("%s stat cards differ" % tag)
			var logo := screen.find_child("Logo", true, false) as TextureRect
			if logo.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
				problems.append("%s logo may distort" % tag)
			var nav: Control = screen.get("_navigation")
			var scroll := screen.find_child("HomeScroll", true, false) as Control
			if scroll.get_global_rect().end.y > nav.get_global_rect().position.y + 1.0:
				problems.append("%s content under navigation" % tag)
			for node_name: String in ["Title", "Subtitle", "Caption"]:
				for label_node: Node in screen.find_children(node_name, "Label", true, false):
					var label := label_node as Label
					var needed: float = label.get_theme_font("font").get_string_size(TranslationServer.translate(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1,
						label.get_theme_font_size("font_size")).x
					if label.is_visible_in_tree() and label.autowrap_mode == TextServer.AUTOWRAP_OFF and needed > label.size.x + 2.0:
						problems.append("%s %s clipped" % [tag, label.text])
			screen.free()
	TranslationServer.set_locale("en")
	_view.size = Vector2i(1080, 2337)
	_check.call(problems.is_empty(), "Home fits 360–430 pt in EN/TR: equal cards, 44 pt targets, nothing under the nav %s"
		% [problems.slice(0, 6)])
	var tall: Control = await _open()
	await _frames(4)
	var nav_top: float = (tall.get("_navigation") as Control).get_global_rect().position.y
	var last: float = (tall.find_child("Stats", true, false) as Control).get_global_rect().end.y
	_check.call(nav_top - last < ArenaPremiumTheme.px(60), "tall phones leave no large empty band above the navigation")
	tall.free()


func _routing() -> void:
	_progress(145, 3)
	var tree: SceneTree = _runner.get_tree()
	var screen: Control = await _open()
	var nav: ArcadeBottomNavigation = screen.get("_navigation")
	_check.call(nav != null and nav.active_destination == 0, "Home keeps Home selected in the navigation")
	var home := screen.find_child("HomeBody", true, false) as HomeView
	var calls: Array[int] = [0]
	home.set("_play", func() -> void: calls[0] += 1)
	home.play_button.pressed.emit()
	home.play_button.pressed.emit()
	_check.call(calls[0] == 1 and home.play_button.disabled, "a double tap on Play starts one run")
	screen.free()
	for target: Array in [["GameModes", "res://scenes/mode_selection.tscn"], ["Missions", "res://scenes/progression.tscn"],
			["DailyChallenge", "res://scenes/progression.tscn"], ["Avatar", "res://scenes/progression.tscn"], ["PersonalBest", "res://scenes/statistics.tscn"]]:
		SceneRouter.menu()
		await _wait(tree, MENU)
		(tree.current_scene.find_child(target[0], true, false) as Control).emit_signal("pressed")
		_check.call(await _wait(tree, target[1]), "%s opens %s" % [target[0], str(target[1]).get_file()])
	SceneRouter.menu()
	await _wait(tree, MENU)
	(tree.current_scene.find_child("WalletPill", true, false) as PremiumWalletPill).add_pressed.emit()
	_check.call(await _wait(tree, "res://scenes/cosmetic_shop.tscn") and tree.current_scene.get("page") == &"sc",
		"wallet plus opens the SC packs")
	SceneRouter.menu()
	await _wait(tree, MENU)
	(tree.current_scene.find_child("Play", true, false) as Button).pressed.emit()
	_check.call(await _wait(tree, "res://scenes/gameplay.tscn"), "Play starts the selected mode")
	SceneRouter.menu()
	await _wait(tree, MENU)


func _wait(tree: SceneTree, path: String) -> bool:
	for attempt: int in range(40):
		if tree.current_scene != null and tree.current_scene.scene_file_path == path:
			await tree.process_frame
			return true
		await tree.process_frame
	return false


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame

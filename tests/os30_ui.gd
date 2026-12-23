extends RefCounted

## OS-30 Arena + Player Progression redesign: states, routing, data binding, layout, assets, cleanup.

const ARENA: String = "res://scenes/competition.tscn"
const PROGRESSION: String = "res://scenes/progression.tscn"
const FLAGS: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_SEASONS",
	"FEATURE_RANKED_PLAY", "FEATURE_GLOBAL_LEADERBOARDS", "FEATURE_DUELS", "FEATURE_FRIENDS",
	"FEATURE_ONLINE_DAILY_CHALLENGES"]
const KEYS: Array[String] = ["OS30_ARENA_TITLE", "OS30_ARENA_SUBTITLE", "OS30_PLAY_RANKED", "OS30_LEADERBOARDS",
	"OS30_DUELS", "OS30_FRIENDS", "OS30_DAILY", "OS30_LOCAL_TASKS", "OS30_PROGRESSION_TITLE",
	"OS30_DAILY_MISSIONS", "OS30_WEEKLY", "OS30_ACHIEVEMENTS", "OS30_REWARDS", "OS30_PLAYER_PROFILE",
	"ARENA_EXPLORE_SEASON", "OS30_OPEN_CHALLENGE", "OS30_STATUS_SIGNED_OUT", "OS30_STATUS_CONNECTING",
	"OS30_SEASON_NAME", "OS30_LIVE", "OS30_REMAINING", "OS30_XP_TO_LEVEL", "OS30_LOCAL_PLAYER"]

var _check: Callable
var _runner: Node


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	SaveService.store = SaveStore.new(directory.path_join("os30-profile.json"))
	SaveService.store.onboarding_complete = true
	_assets()
	_localization()
	_connectivity()
	_xp_and_rewards()
	await _season_states()
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	await _arena_layout()
	await _arena_offline()
	await _progression_dashboard()
	await _routing()
	OnlineService.features = saved_features
	OnlineService.player = saved_player


func _assets() -> void:
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 32:
			missing.append(id)
	_check.call(missing.is_empty(), "OS-30 illustrations all load at usable resolution %s" % [missing])
	var hero: Texture2D = ArenaPremiumTheme.texture("season_trophy")
	_check.call(hero != null and hero.get_width() <= 512, "hero art stays within the texture budget")
	_check.call(ArenaPremiumTheme.texture("does_not_exist") == null, "missing illustrations are detected, not faked")


func _localization() -> void:
	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing: Array[String] = []
		for key: String in KEYS:
			if TranslationServer.translate(key) == key:
				missing.append(key)
		_check.call(missing.is_empty(), "%s translates every OS-30 string %s" % [language, missing])
	TranslationServer.set_locale("tr")
	_check.call(TranslationServer.translate("OS30_PLAY_RANKED") == "Dereceli Oyna"
		and TranslationServer.translate("OS30_OPEN_CHALLENGE") == "Mücadeleye Başla"
		and TranslationServer.translate("OS30_PROGRESSION_TITLE") == "Oyuncu İlerlemesi", "Turkish copy matches the spec")
	TranslationServer.set_locale(locale)


func _connectivity() -> void:
	var state := OnlineService.State
	_check.call(ArenaPremiumTheme.connectivity(true, state.OFFLINE, false) == &"signed_out",
		"signed-out players are not shown as Offline")
	_check.call(ArenaPremiumTheme.connectivity(true, state.ONLINE, true) == &"online", "online state")
	_check.call(ArenaPremiumTheme.connectivity(true, state.CONNECTING, false) == &"connecting"
		and ArenaPremiumTheme.connectivity(true, state.AUTHENTICATING, false) == &"connecting", "connecting state")
	_check.call(ArenaPremiumTheme.connectivity(true, state.DEGRADED, false, "NETWORK_ERROR") == &"offline"
		and ArenaPremiumTheme.connectivity(false, state.OFFLINE, false) == &"offline", "real offline states")
	_check.call(ArenaPremiumTheme.connectivity(true, state.DEGRADED, false, "HTTP_503") == &"unavailable",
		"server failure is distinguished from offline")
	_check.call(ArenaPremiumTheme.connectivity(true, state.SESSION_EXPIRED, false) == &"signed_out",
		"expired session asks to sign in")


func _xp_and_rewards() -> void:
	var locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var copy: Dictionary = ProgressionDashboardView.xp_copy({"level": 2, "earned": 145, "required": 230, "remaining": 85,
		"total_xp": 245})
	_check.call(copy["progress"] == "145 / 230 XP" and copy["remaining"] == "85 XP to Level 3",
		"XP copy uses per-level thresholds, not lifetime XP")
	var maxed: Dictionary = ProgressionDashboardView.xp_copy({"level": 100, "earned": 0, "required": 0, "remaining": 0})
	_check.call(maxed["remaining"] == "", "max level shows no next-level target")
	TranslationServer.set_locale(locale)
	_check.call(ProgressionDashboardView.claimable_rewards({}) == 0
		and ProgressionDashboardView.claimable_rewards({"a": {"claimed_at": 0}, "b": {"claimed_at": 5}}) == 1,
		"claimable rewards count only unclaimed ledger entries")
	_check.call(ProgressionDashboardView.avatar_texture("avatar_default").resource_path.ends_with("hooded_avatar.svg")
		and ProgressionDashboardView.avatar_texture("avatar_dragon").resource_path.ends_with("avatar_dragon.svg")
		and ProgressionDashboardView.avatar_texture("avatar_unknown").resource_path.ends_with("hooded_avatar.svg"),
		"equipped avatar art resolves with a safe default")


func _season_states() -> void:
	var card := SeasonHeroCard.new()
	_runner.add_child(card)
	await _frames(2)
	_check.call(card.state == &"loading" and card.cta().disabled and not card.is_live(), "season loading skeleton")
	card.apply_season({"season_number": 5, "status": "ACTIVE", "remaining_ms": (12 * 24 + 14) * 3_600_000})
	_check.call(card.is_live() and card.find_child("SeasonTitle", true, false).text == tr("OS30_SEASON_NAME") % 5
		and not card.cta().disabled, "active season shows LIVE, title and countdown from data")
	card.apply_season({"season_number": 4, "status": "ENDED", "remaining_ms": 9_000_000})
	_check.call(not card.is_live(), "ended season never claims LIVE")
	card.show_unavailable("OS24_NO_ACTIVE")
	_check.call(card.state == &"unavailable" and not card.is_live() and card.trophy.visible,
		"no active season keeps the illustration without fake LIVE")
	card.show_signed_out()
	_check.call(card.state == &"signed_out" and card.cta().text == "OS28_SIGN_IN", "signed-out hero offers Sign In")
	card.queue_free()
	await _frames(1)


func _arena_layout() -> void:
	OnlineService.player = {}
	for flag: String in FLAGS:
		OnlineService.features[flag] = true
	for viewport_size: Vector2i in [Vector2i(1080, 1920), Vector2i(1080, 2340), Vector2i(1440, 1920)]:
		var viewport := _viewport(viewport_size)
		var screen := _open(viewport, ARENA)
		await _frames(4)
		var label: String = "%dx%d" % [viewport_size.x, viewport_size.y]
		var grid := screen.find_child("ModuleGrid", true, false) as GridContainer
		_check.call(grid != null and grid.columns == 2 and grid.get_child_count() == 4, "%s Arena 2×2 grid" % label)
		var tile := grid.get_child(1) as CompetitionModuleTile
		var badge := tile.find_child("NotificationBadge", true, false) as Control
		_check.call(not badge.visible, "%s no notification badge without real counts" % label)
		tile.set_badge_count(2)
		_check.call(badge.visible and tile.badge_label.text == "2", "%s badge shows a real pending count" % label)
		tile.set_badge_count(0)
		_check.call(not badge.visible, "%s badge clears when nothing is pending" % label)
		var order: Array[String] = []
		var body := screen.find_child("ArenaBody", true, false)
		for child: Node in body.get_children():
			order.append(String(child.name))
		_check.call(order == ["SeasonHeroCard", "RankedPlayCard", "MatchGrid", "ModuleGrid", "LocalTasks"],
			"%s Arena section order %s" % [label, order])
		_check.call(_stacked(body), "%s Arena sections do not overlap" % label)
		if viewport_size.y > 2000:
			var hero := body.get_child(0) as Control
			_check.call(hero.size.y > ArenaPremiumTheme.px(150) + 1.0 and hero.size.y <= ArenaPremiumTheme.px(165) + 1.0,
				"%s tall screens grow the hero within spec (%d)" % [label, hero.size.y])
		_check.call(_nav_active(screen) == 1, "%s Arena highlights Competition" % label)
		var nav := screen.find_child("BottomNavigation", true, false) as Control
		_check.call(nav.get_global_rect().end.y <= viewport_size.y + 1, "%s nav stays on screen" % label)
		var status := screen.find_child("ArenaStatus", true, false) as ArenaStatusIndicator
		_check.call(status != null and status.kind == ArenaPremiumTheme.connectivity(true, OnlineService.state, false,
			OnlineService.last_code), "%s header status reflects real connectivity" % label)
		var season := screen.get("_season_card") as SeasonHeroCard
		_check.call(season.state == &"signed_out", "%s signed-out Arena shows the hero with a sign-in action" % label)
		var ranked := screen.get("_ranked_card") as RankedPlayCard
		_check.call(not ranked.find_child("ComingSoon", true, false).visible, "%s ranked available when enabled" % label)
		var blocking: Array[String] = []
		_blockers(body, blocking)
		_check.call(blocking.is_empty(), "%s decorative layers never take touches %s" % [label, blocking])
		var spill: Array[String] = []
		_spill(screen, float(viewport_size.x), spill)
		_check.call(spill.is_empty(), "%s Arena fits the width %s" % [label, spill])
		if viewport_size.x > 1180:
			var card := body.get_child(0) as Control
			_check.call(card.size.x <= 1180 and card.get_global_rect().get_center().x > viewport_size.x * 0.45,
				"tablet keeps the phone column centered")
		var trophy: IllustratedIcon = season.trophy
		var pulse_alive: bool = trophy.is_pulsing() or SettingsService.reduced_motion
		var tween: Tween = trophy.get("_pulse")
		_check.call(pulse_alive, "%s trophy glow pulse runs" % label)
		viewport.queue_free()
		await _frames(2)
		_check.call(tween == null or not tween.is_valid(), "%s pulse tween is released with the screen" % label)
	OnlineService.features.erase("FEATURE_RANKED_PLAY")
	var viewport := _viewport(Vector2i(1080, 1920))
	var screen := _open(viewport, ARENA)
	await _frames(3)
	var ranked := screen.get("_ranked_card") as RankedPlayCard
	_check.call(ranked.find_child("ComingSoon", true, false).visible, "ranked shows Coming soon when disabled")
	viewport.queue_free()
	await _frames(2)
	OnlineService.features["FEATURE_RANKED_PLAY"] = true


func _arena_offline() -> void:
	var base: String = OnlineService.get("_base")
	OnlineService.set("_base", "")
	var viewport := _viewport(Vector2i(1080, 1920))
	var screen := _open(viewport, ARENA)
	await _frames(3)
	var season := screen.get("_season_card") as SeasonHeroCard
	var status := screen.find_child("ArenaStatus", true, false) as ArenaStatusIndicator
	_check.call(season.state == &"offline" and season.cta().text == "OS10_REFRESH" and status.kind == &"offline",
		"offline Arena keeps the hero with a Refresh action and an Offline status")
	_check.call(screen.find_child("LocalTasks", true, false) != null, "local tasks stay available offline")
	viewport.queue_free()
	await _frames(2)
	OnlineService.set("_base", base)


func _progression_dashboard() -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var saved_avatar: String = CosmeticService.loadout.avatar_id
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for viewport_size: Vector2i in [Vector2i(1080, 1920), Vector2i(1080, 2340)]:
			var viewport := _viewport(viewport_size)
			var screen := _open(viewport, PROGRESSION, &"dashboard")
			await _frames(4)
			var label: String = "%s %dx%d" % [language, viewport_size.x, viewport_size.y]
			var body := screen.get("_body") as VBoxContainer
			var order: Array[String] = []
			for child: Node in body.get_children():
				order.append(String(child.name))
			_check.call(order == ["ProfileHero", "DailyHero", "Row_missions", "Row_weekly", "Row_achievements",
				"Row_rewards", "Row_profile"], "%s Progression section order %s" % [label, order])
			_check.call(_stacked(body), "%s Progression sections do not overlap" % label)
			_check.call(_nav_active(screen) == 3, "%s Progression highlights Profile" % label)
			var missions: Array[Dictionary] = domain.daily_missions()
			var done: int = missions.filter(func(item: Dictionary) -> bool: return item["completed"]).size()
			var counter := body.get_node("Row_missions").find_child("Counter", true, false) as Label
			_check.call(counter.text == tr("PROG_COUNTER") % [done, missions.size()], "%s mission progress is real" % label)
			var achievements: Array[Dictionary] = domain.achievements()
			var unlocked: int = achievements.filter(func(item: Dictionary) -> bool: return int(item["unlocked_at"]) > 0).size()
			var meter := body.get_node("Row_achievements").find_child("Meter", true, false) as ProgressBar
			_check.call(int(meter.value) == unlocked and int(meter.max_value) == achievements.size(),
				"%s achievement progress is real" % label)
			var ready: int = ProgressionDashboardView.claimable_rewards(domain.data["reward_ledger"])
			_check.call((body.get_node("Row_rewards").find_child("ClaimableBadge", true, false) != null) == (ready > 0),
				"%s reward badge only when something is claimable" % label)
			var level: Dictionary = domain.level_progress()
			var xp := screen.get("_xp_meter") as ProgressBar
			_check.call(xp is PremiumProgressBar and int(xp.value) == int(level["earned"])
				and int(xp.max_value) == maxi(1, int(level["required"])), "%s XP bar uses per-level progress" % label)
			var rules := body.get_node("DailyHero").find_child("Rules", true, false) as Label
			_check.call(rules.text == tr("PROG_DAILY_RULES") % DailyChallenge.ROUND_COUNT,
				"%s daily rules come from the real mode" % label)
			var spill: Array[String] = []
			_spill(screen, float(viewport_size.x), spill)
			_check.call(spill.is_empty(), "%s Progression fits the width %s" % [label, spill])
			var blocking: Array[String] = []
			_blockers(body, blocking)
			_check.call(blocking.is_empty(), "%s Progression decorations never take touches %s" % [label, blocking])
			screen.call("_apply_safe_rect", Rect2(0, 120, 1080, viewport_size.y - 200), Rect2(Vector2.ZERO, viewport_size))
			var margin := screen.get("_margin") as MarginContainer
			_check.call(margin.get_theme_constant("margin_top") >= 120 and margin.get_theme_constant("margin_bottom") >= 80,
				"%s safe area insets are respected" % label)
			viewport.queue_free()
			await _frames(2)
	TranslationServer.set_locale("en")
	CosmeticService.loadout.avatar_id = "avatar_dragon"
	var viewport := _viewport(Vector2i(1080, 1920))
	var screen := _open(viewport, PROGRESSION, &"dashboard")
	await _frames(3)
	var portrait := screen.find_child("Portrait", true, false) as TextureRect
	_check.call(portrait != null and portrait.texture.resource_path.ends_with("avatar_dragon.svg"),
		"profile hero renders the equipped avatar")
	viewport.queue_free()
	await _frames(2)
	CosmeticService.loadout.avatar_id = saved_avatar


func _routing() -> void:
	var tree: SceneTree = _runner.get_tree()
	OnlineService.player = {}
	var cases: Array = [
		[ARENA, "LocalTasks", PROGRESSION],
		[ARENA, "OS30_LEADERBOARDS", "res://scenes/competition_leaderboards.tscn"],
		[ARENA, "OS30_DUELS", SceneRouter.AUTH_PATH],
		[ARENA, "OS30_FRIENDS", SceneRouter.AUTH_PATH],
		[ARENA, "OS30_DAILY", SceneRouter.AUTH_PATH],
		[ARENA, "RankedPlayCard", SceneRouter.AUTH_PATH],
		[ARENA, "ExploreSeason", SceneRouter.AUTH_PATH],
		[PROGRESSION, "Row_missions", PROGRESSION],
		[PROGRESSION, "Row_weekly", PROGRESSION],
		[PROGRESSION, "Row_achievements", PROGRESSION],
		[PROGRESSION, "Row_rewards", PROGRESSION],
		[PROGRESSION, "Row_profile", PROGRESSION],
		[PROGRESSION, "OpenChallenge", PROGRESSION],
		[PROGRESSION, "ProfileHero", PROGRESSION],
	]
	var pages: Dictionary = {"Row_missions": &"missions", "Row_weekly": &"weekly", "Row_achievements": &"achievements",
		"Row_rewards": &"rewards", "Row_profile": &"profile", "OpenChallenge": &"daily", "ProfileHero": &"profile",
		"LocalTasks": &"dashboard"}
	for item: Array in cases:
		if item[0] == ARENA:
			SceneRouter.competition()
		else:
			SceneRouter.progression(&"dashboard")
		await _frames(4)
		var screen: Node = tree.current_scene
		var button := _press_target(screen, item[1])
		if button == null:
			_check.call(false, "%s exposes %s" % [item[0].get_file(), item[1]])
			continue
		button.pressed.emit()
		await _frames(4)
		var arrived: Node = tree.current_scene
		var ok: bool = arrived != null and arrived.scene_file_path == item[2]
		if ok and pages.has(item[1]):
			ok = arrived.get("page") == pages[item[1]]
		_check.call(ok, "%s %s routes to %s" % [item[0].get_file().get_basename(), item[1], item[2].get_file()])
	SceneRouter.progression(&"dashboard")
	await _frames(4)
	(tree.current_scene.find_child("Back", true, false) as Button).pressed.emit()
	await _frames(4)
	_check.call(tree.current_scene.scene_file_path == "res://scenes/main_menu.tscn", "Progression back returns home")
	for index: int in 5:
		SceneRouter.competition()
		await _frames(4)
		var items := tree.current_scene.find_child("NavigationItems", true, false)
		(items.get_child(index) as Button).pressed.emit()
		await _frames(4)
		var expected: Array[String] = ["res://scenes/main_menu.tscn", ARENA, "res://scenes/mode_selection.tscn", "res://scenes/cosmetic_shop.tscn", PROGRESSION]
		_check.call(tree.current_scene.scene_file_path == expected[index], "bottom nav item %d routes" % index)
	SceneRouter.menu()
	await _frames(4)


func _press_target(screen: Node, target: String) -> BaseButton:
	var node: Node = screen.find_child(target, true, false)
	if node is GradientCard:
		return (node as GradientCard).hit
	if node is BaseButton:
		return node as BaseButton
	for button: Node in screen.find_children("*", "Button", true, false):
		if (button as Button).text == target:
			return button as Button
	return null


func _viewport(viewport_size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = viewport_size
	_runner.add_child(viewport)
	return viewport


func _open(viewport: SubViewport, path: String, page: StringName = &"") -> Control:
	var screen := (load(path) as PackedScene).instantiate() as Control
	if page != &"":
		screen.set("page", page)
	viewport.add_child(screen)
	return screen


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame


func _nav_active(screen: Node) -> int:
	var items := screen.find_child("NavigationItems", true, false)
	if items == null or items.get_child_count() != 5:
		return -2
	for index: int in 5:
		if (items.get_child(index) as PremiumNavigationItem).active:
			return int(ArcadeBottomNavigation.DESTINATIONS[index]["route"])
	return -1


func _stacked(body: Node) -> bool:
	var bottom: float = -INF
	for child: Node in body.get_children():
		var rect: Rect2 = (child as Control).get_global_rect()
		if rect.position.y < bottom - 0.5 or rect.size.y <= 0.0:
			return false
		bottom = rect.end.y
	return true


## Only real buttons and scroll areas may stop input inside the redesigned bodies.
func _blockers(node: Node, found: Array[String]) -> void:
	if node is Control and not (node is BaseButton or node is ScrollContainer) \
			and (node as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
		found.append(String(node.name))
	for child: Node in node.get_children():
		_blockers(child, found)


func _spill(node: Node, width: float, found: Array[String]) -> void:
	if node is Control and (node as Control).is_visible_in_tree() and not node is PremiumSurface \
			and not node.get_parent() is IllustratedIcon:
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			found.append(String(node.name))
	for child: Node in node.get_children():
		_spill(child, width, found)

extends RefCounted

## OS-33 Player Profile + Customize redesign: real data binding, card states, purchase rules, preview isolation,
## navigation and layout. Uses a throwaway save; the player's own profile is never touched.

const PROGRESSION: String = "res://scenes/progression.tscn"
const SHOP: String = "res://scenes/cosmetic_shop.tscn"
const SETTINGS: String = "res://scenes/settings.tscn"
const FLAGS: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_GUEST_ACCOUNT_UPGRADE"]
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932), Vector2i(820, 1180)]
## Test-only progression: values exist so the bindings can be compared against them, never shown in production.
const PROGRESS: Dictionary = {
	"profile": {"display_name": "", "total_xp": 145, "total_successful_rounds": 7, "total_completed_runs": 12,
		"longest_correct_streak": 6, "current_daily_streak": 0},
	"unlocked_achievements": {"ACH_001": 100, "ACH_002": 300, "ACH_011": 200},
}

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	var saved_progression: PlayerProgression = ProgressionService.progression
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_locale: String = TranslationServer.get_locale()
	DirAccess.remove_absolute(directory.path_join("os33-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os33-profile.json"))
	SaveService.store.onboarding_complete = true
	ProgressionService.progression = PlayerProgression.new(PROGRESS.duplicate(true))
	_reload_cosmetics()
	for flag: String in FLAGS:
		OnlineService.features[flag] = true
	OnlineService.player = {}
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	_assets()
	_localization()
	_profile_rules()
	_card_rules()
	await _profile_screen()
	await _customize_screen()
	await _purchases()
	await _layout()
	await _routing()
	_view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player
	TranslationServer.set_locale(saved_locale)
	ProgressionService.progression = saved_progression
	SaveService.store = saved_store
	_reload_cosmetics()


func _reload_cosmetics() -> void:
	if ProgressionService.changed.is_connected(CosmeticService._on_progression_changed):
		ProgressionService.changed.disconnect(CosmeticService._on_progression_changed)
	CosmeticService._ready()


func _assets() -> void:
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.PROFILE_ASSETS + ArenaPremiumTheme.CUSTOMIZE_ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 32:
			missing.append(id)
	_check.call(missing.is_empty(), "every OS-33 icon and illustration loads %s" % [missing])
	var symbols: Array = ProfileView.BADGE_SYMBOLS.values()
	var unique: Dictionary = {}
	for symbol: String in symbols:
		unique[symbol] = true
	_check.call(unique.size() == symbols.size() and symbols.size() >= 10, "each achievement category has its own badge icon")
	var ids := PackedStringArray()
	for item: CosmeticDefinition in CosmeticService.catalog.all_items():
		ids.append(item.cosmetic_id)
	_check.call(ShopProductIcons.missing_paths(ids).is_empty(), "every catalog product has a cached thumbnail")
	for folder: String in ["res://assets/profile", "res://assets/customize"]:
		_check.call(FileAccess.file_exists(folder.path_join("LICENSE.md")), "%s records the asset source" % folder)


func _localization() -> void:
	var keys: Dictionary = {}
	var pattern := RegEx.new()
	pattern.compile("\"(OS33_[A-Z0-9_]+)\"")
	for file: String in ["res://ui/progression/profile_view.gd", "res://ui/progression/progression_screen.gd",
			"res://ui/cosmetics/shop_screen.gd", "res://ui/cosmetics/cosmetic_product_card.gd",
			"res://ui/components/premium/premium_wallet_pill.gd"]:
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(file)):
			keys[found.get_string(1)] = true
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				missing.append(key)
		_check.call(missing.is_empty() and keys.size() >= 15, "%s translates all %d OS-33 strings %s" % [language, keys.size(), missing])
	TranslationServer.set_locale("tr")
	_check.call(TranslationServer.translate("OS33_SAVE_PROGRESS") == "İlerlemeni farklı cihazlarda koru."
		and TranslationServer.translate("COS_EQUIPPED") == "Kullanılıyor" and TranslationServer.translate("COS_EQUIP") == "Kullan"
		and TranslationServer.translate("COS_PREVIEW") == "Önizleme", "Turkish copy matches the spec")
	TranslationServer.set_locale("en")
	_check.call(TranslationServer.translate("OS33_SAVE_PROGRESS") == "Save your progress across devices.", "guest invite copy matches the spec")


func _profile_rules() -> void:
	var progression: PlayerProgression = ProgressionService.progression
	var shown: Array[Dictionary] = ProfileView.showcase(progression.achievements())
	var ids: Array = shown.map(func(item: Dictionary) -> String: return str(item["id"]))
	_check.call(shown.size() == ProfileView.SHOWCASE_SIZE and ids.slice(0, 3) == ["ACH_002", "ACH_011", "ACH_001"]
		and int(shown[3]["unlocked_at"]) <= 0, "showcase puts real unlocks first (newest first) then the closest locked goals %s" % [ids])
	var fresh := PlayerProgression.new({})
	var empty_showcase: Array[Dictionary] = ProfileView.showcase(fresh.achievements())
	_check.call(empty_showcase.all(func(item: Dictionary) -> bool: return int(item["unlocked_at"]) <= 0),
		"a new player sees only locked badges, nothing is granted for display")
	var profile: Dictionary = progression.data["profile"]
	var values: Array = ProfileView.QUICK_STATS.map(func(row: Array) -> int: return ProfileView.quick_stat_value(profile, row[0]))
	_check.call(values == [7, 12, 6, 145], "quick stats read the saved profile fields %s" % [values])
	var level: Dictionary = progression.level_progress()
	_check.call(int(level["earned"]) <= int(level["required"]) and int(level["remaining"]) == int(level["required"]) - int(level["earned"]),
		"XP bar uses progress within the current level")


func _card_rules() -> void:
	var catalog: CosmeticCatalog = CosmeticService.catalog
	var for_sale: CosmeticDefinition = null
	var not_for_sale: CosmeticDefinition = null
	for item: CosmeticDefinition in catalog.all_items():
		if for_sale == null and item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE and item.price_sc > 0:
			for_sale = item
		if not_for_sale == null and item.unlock_policy != CosmeticDefinition.UnlockPolicy.COIN_PURCHASE \
				and item.unlock_policy != CosmeticDefinition.UnlockPolicy.DEFAULT:
			not_for_sale = item
	var s := CosmeticProductCard
	_check.call(s.state_for(for_sale, false, false) == s.State.PURCHASABLE and s.state_for(for_sale, true, false) == s.State.OWNED
		and s.state_for(for_sale, true, true) == s.State.EQUIPPED, "owned/equipped/purchasable states follow the inventory")
	_check.call(not_for_sale == null or s.state_for(not_for_sale, false, false) == s.State.LOCKED,
		"items that cannot be bought are Locked, never Buy")
	for owned: bool in [false, true]:
		for equipped: bool in [false, true]:
			var card := CosmeticProductCard.new(for_sale, owned, equipped and owned)
			var action: String = card.action_button.text
			_check.call(owned or action != "COS_EQUIP", "unowned items never offer Equip (owned=%s)" % owned)
			_check.call(card.find_children("Preview", "", true, false).size() == 1 and card.find_children("Action", "", true, false).size() == 1,
				"each card has exactly one Preview and one action")
			if not owned:
				var price := card.find_child("Price", true, false)
				_check.call(price != null and str(for_sale.price_sc) in str(price.get("label").text if price.get("label") else ""),
					"price comes from the catalog (%d SC)" % for_sale.price_sc)
			card.free()


func _open(path: String, page: StringName) -> Control:
	var screen := (load(path) as PackedScene).instantiate() as Control
	screen.set("page", page)
	_view.add_child(screen)
	await _frames(4)
	return screen


func _profile_screen() -> void:
	OnlineService.player = {}
	var screen: Control = await _open(PROGRESSION, &"profile")
	_check.call(screen.find_child("QuickActions", true, false).find_child("Settings", false, false) is GradientCard,
		"Settings quick card sits beside Statistics and Customize")
	for node_name: String in ["Statistics", "Customize", "Settings", "StatTiles", "EditProfile", "AccountCard", "ViewAll", "EditAvatar"]:
		_check.call(screen.find_child(node_name, true, false) != null, "profile shows %s" % node_name)
	_check.call(screen.find_child("Back", true, false) == null, "profile from the bottom nav has no Back button")
	_check.call(screen.find_child("SignIn", true, false) != null and screen.find_child("CreateAccount", true, false) != null,
		"guests see Sign In and Create Account")
	var badges: Array[Node] = screen.find_children("Badge_*", "Button", true, false)
	_check.call(badges.size() == ProfileView.SHOWCASE_SIZE, "five showcase badges")
	var locked_art: Array = badges.filter(func(badge: Node) -> bool: return not bool(badge.get_meta("unlocked", false))) \
		.map(func(badge: Node) -> Texture2D: return (badge.find_child("Symbol", true, false) as TextureRect).texture)
	_check.call(not locked_art.is_empty() and locked_art.all(func(art: Texture2D) -> bool: return art == ArenaPremiumTheme.texture("ach_lock")),
		"locked badges show a lock")
	var unlocked_before: Dictionary = (ProgressionService.progression.data["unlocked_achievements"] as Dictionary).duplicate()
	for badge: Node in badges:
		if not bool(badge.get_meta("unlocked", false)):
			(badge as Button).pressed.emit()
			break
	await _frames(2)
	_check.call(screen.find_child("AchievementDialog", true, false) != null
		and ProgressionService.progression.data["unlocked_achievements"] == unlocked_before,
		"tapping a locked badge shows details and grants nothing")
	screen.call("handle_back")
	await _frames(2)
	_check.call(screen.find_child("AchievementDialog", true, false) == null and _runner.get_tree().current_scene != screen,
		"Back closes the badge dialog first")
	screen.free()
	SceneRouter.set("_secondary_profile", false)
	var secondary: Control = (load(PROGRESSION) as PackedScene).instantiate() as Control
	secondary.set("page", &"profile")
	secondary.set("secondary", true)
	_view.add_child(secondary)
	await _frames(3)
	_check.call(secondary.find_child("Back", true, false) != null, "profile opened from Progression keeps Back")
	secondary.free()
	OnlineService.player = {"id": "p", "username": "reflex_ace", "displayName": "Reflex Ace", "accountState": "linked"}
	var signed: Control = await _open(PROGRESSION, &"profile")
	_check.call(signed.find_child("SignIn", true, false) == null and signed.find_child("SyncStatus", true, false) != null,
		"signed-in players see account and sync status instead of the invite")
	_check.call((signed.find_child("DisplayName", true, false) as Label).text == "reflex_ace", "the profile shows the username as the name")
	signed.free()
	OnlineService.player = {}


func _customize_screen() -> void:
	var screen: Control = await _open(SHOP, &"customization")
	var pill := screen.find_child("WalletPill", true, false) as PremiumWalletPill
	_check.call(pill != null and pill.amount.text.contains(str(CosmeticService.wallet_balance())), "wallet pill shows the real balance")
	var chips: Array[Node] = screen.find_children("Category_*", "Button", true, false)
	_check.call(chips.size() == 10, "All, eight category chips and Bundles")
	var catalog: CosmeticCatalog = CosmeticService.catalog
	var problems: Array[String] = []
	for index: int in range(1, 9):
		screen.call("_select_category", index)
		await _frames(14)
		var cards: Array[Node] = screen.find_children("Product_*", "", true, false)
		var expected: int = catalog.all_items().filter(func(item: CosmeticDefinition) -> bool: return item.category == index - 1).size()
		if cards.size() != expected:
			problems.append("%d: %d/%d" % [index, cards.size(), expected])
	_check.call(problems.is_empty(), "each chip filters to its own category %s" % [problems])
	screen.call("_select_category", 0)
	await _frames(14)
	_check.call(screen.find_children("Product_*", "", true, false).size() == catalog.all_items().size(), "All lists every product")
	screen.call("_select_category", 8)
	await _frames(4)
	var strip := screen.find_child("Categories", true, false) as ScrollContainer
	var chip := screen.find_child("Category_8", true, false) as Control
	_check.call(strip != null and chip.get_global_rect().end.x <= strip.get_global_rect().end.x + 2.0, "selected chip scrolls into view")
	# Preview isolation: inventory, loadout and wallet stay as they were.
	screen.call("_select_category", 1)
	await _frames(2)
	var before: Array = [CosmeticService.inventory.export_data(), CosmeticService.loadout.to_dictionary(), CosmeticService.wallet_balance()]
	var card := screen.find_child("Product_theme_cyberpunk", true, false) as CosmeticProductCard
	card.preview_requested.emit()
	await _frames(3)
	var dialog: ProductPreviewDialog = screen.get("_preview_dialog")
	_check.call(dialog.visible, "Preview opens the preview dialog")
	dialog.close()
	await _frames(2)
	_check.call([CosmeticService.inventory.export_data(), CosmeticService.loadout.to_dictionary(), CosmeticService.wallet_balance()] == before,
		"previewing never changes inventory, loadout or wallet")
	screen.free()


func _purchases() -> void:
	var screen: Control = await _open(SHOP, &"customization")
	screen.call("_select_category", 1)
	await _frames(2)
	var balance: int = CosmeticService.wallet_balance()
	var item: CosmeticDefinition = CosmeticService.catalog.get_item("theme_cyberpunk")
	var card := screen.find_child("Product_theme_cyberpunk", true, false) as CosmeticProductCard
	card.action_requested.emit()
	await _frames(2)
	_check.call(not CosmeticService.owned(item.cosmetic_id) and CosmeticService.wallet_balance() == balance,
		"Buy only asks for confirmation; nothing is granted before the purchase completes")
	screen.free()
	var bought: Dictionary = await CosmeticService.purchase(item.cosmetic_id)
	_check.call(bought.get("status") == EconomyService.RESULT_SUCCESS and CosmeticService.wallet_balance() == balance - item.price_sc,
		"purchase spends the catalog price once")
	var again: Dictionary = await CosmeticService.purchase(item.cosmetic_id)
	_check.call(again.get("status") != EconomyService.RESULT_SUCCESS or bool(again.get("duplicate", false)),
		"buying an owned item again does not charge twice")
	_check.call(CosmeticService.wallet_balance() == balance - item.price_sc, "wallet unchanged after the duplicate attempt")
	var expensive: CosmeticDefinition = null
	for candidate: CosmeticDefinition in CosmeticService.catalog.all_items():
		if candidate.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE and candidate.price_sc > CosmeticService.wallet_balance() \
				and not CosmeticService.owned(candidate.cosmetic_id) and candidate.required_player_level <= 1:
			expensive = candidate
			break
	if expensive != null:
		var poor: Dictionary = await CosmeticService.purchase(expensive.cosmetic_id)
		_check.call(poor.get("status") == EconomyService.RESULT_INSUFFICIENT_FUNDS and not CosmeticService.owned(expensive.cosmetic_id),
			"insufficient funds grants nothing")
	var shop: Control = await _open(SHOP, &"customization")
	shop.call("_select_category", 1)
	await _frames(2)
	var owned_card := shop.find_child("Product_theme_cyberpunk", true, false) as CosmeticProductCard
	_check.call(owned_card.state == CosmeticProductCard.State.OWNED and owned_card.action_button.text == "COS_EQUIP",
		"after a confirmed purchase the card offers Equip")
	owned_card.action_requested.emit()
	await _frames(2)
	var equipped_card := shop.find_child("Product_theme_cyberpunk", true, false) as CosmeticProductCard
	_check.call(CosmeticService.loadout.theme_id == "theme_cyberpunk" and equipped_card.state == CosmeticProductCard.State.EQUIPPED
		and equipped_card.action_button.disabled, "Equip updates the loadout and the card shows Equipped")
	shop.free()


func _layout() -> void:
	var problems: Array[String] = []
	for physical: Vector2i in SIZES:
		_view.size = Vector2i(1080, roundi(1080.0 * physical.y / physical.x))
		for language: String in ["en", "tr"]:
			TranslationServer.set_locale(language)
			for target: Array in [[PROGRESSION, &"profile"], [SHOP, &"customization"]]:
				var screen: Control = await _open(target[0], target[1])
				if target[1] == &"customization":
					screen.call("_select_category", 1)
				await _frames(3)
				var tag: String = "%s %dx%d %s" % [language, physical.x, physical.y, target[1]]
				for node: Node in screen.find_children("*", "Button", true, false):
					var button := node as Button
					if not button.is_visible_in_tree() or button.get_parent() is ScrollContainer:
						continue
					var rect: Rect2 = button.get_global_rect()
					var on_screen: bool = rect.end.y <= _view.size.y and rect.position.y >= 0.0 and node.name != "Overlay"
					# Category chips live in a horizontal scroller, so only their size is checked.
					var overflows: bool = rect.end.x > _view.size.x + 1.0 and not node.name.begins_with("Category_")
					if on_screen and (overflows or minf(rect.size.x, rect.size.y) < ArenaPremiumTheme.px(43.5)):
						problems.append("%s %s %s" % [tag, node.name, rect.size])
				for node: Node in screen.find_children("Product_*", "", true, false):
					var card := node as CosmeticProductCard
					for button: NeonButton in [card.preview_button, card.action_button]:
						var text: String = button.text if button.text.begins_with("COS_") == false else TranslationServer.translate(button.text)
						var font: Font = button.get_theme_font("font")
						var needed: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
						if card.is_visible_in_tree() and needed > button.size.x:
							problems.append("%s %s %s clipped" % [tag, card.name, text])
				screen.free()
	TranslationServer.set_locale("en")
	_view.size = Vector2i(1080, 2337)
	_check.call(problems.is_empty(), "controls fit, keep 44 pt targets and never clip EN/TR action text %s" % [problems.slice(0, 6)])
	_view.size = Vector2i(1640, 2360)
	var tablet: Control = await _open(SHOP, &"customization")
	await _frames(3)
	_check.call((tablet.find_child("ProductGrid", true, false) as GridContainer).columns >= 2, "tablet keeps a multi-column grid")
	tablet.free()
	_view.size = Vector2i(1080, 2337)


func _routing() -> void:
	var tree: SceneTree = _runner.get_tree()
	SceneRouter.progression(&"profile")
	if not await _wait(tree, PROGRESSION):
		_check.call(false, "profile opens")
		return
	(tree.current_scene.find_child("Customize", true, false) as GradientCard).pressed.emit()
	_check.call(await _wait(tree, SHOP) and tree.current_scene.get("page") == &"customization", "Customize card opens Customize")
	var add := tree.current_scene.find_child("AddCoins", true, false) as Button
	var balance: int = CosmeticService.wallet_balance()
	add.pressed.emit()
	_check.call(await _wait(tree, SHOP) and tree.current_scene.get("page") != &"customization" and CosmeticService.wallet_balance() == balance,
		"wallet plus opens the SC packs and grants nothing")
	SceneRouter.customization()
	await _wait_page(tree, &"customization")
	(tree.current_scene as SafeScreen).handle_back()
	_check.call(await _wait(tree, PROGRESSION) and tree.current_scene.get("page") == &"profile", "Back from Customize returns to Profile")
	(tree.current_scene.find_child("QuickActions", true, false).find_child("Settings", true, false) as GradientCard).pressed.emit()
	_check.call(await _wait(tree, SETTINGS), "Settings card opens Settings")
	SceneRouter.progression(&"profile")
	await _wait(tree, PROGRESSION)
	(tree.current_scene.find_child("ViewAll", true, false) as Button).pressed.emit()
	await _frames(3)
	_check.call(tree.current_scene.get("page") == &"achievements", "View All opens Achievements")
	SceneRouter.shop_sc()
	await _wait_page(tree, &"sc")
	await _frames(3)
	var sc_screen: Node = tree.current_scene
	var store_cards: Array[Node] = sc_screen.find_children("Store_*", "", true, false)
	var buy_blocked: bool = store_cards.all(func(card: Node) -> bool:
		var action := card.find_child("Action", true, false) as Button
		return action != null and (action.disabled or MonetizationService.product_purchase_available()))
	_check.call(store_cards.size() == 8 and sc_screen.find_child("ScHero", true, false) != null
		and sc_screen.find_child("AdOffer", true, false) != null and buy_blocked,
		"SC packs use the Customize card design and never sell without a store price (%d cards)" % store_cards.size())
	(sc_screen as SafeScreen).handle_back()
	await _wait_page(tree, &"customization")
	_check.call(tree.current_scene.get("page") == &"customization", "Back from SC packs returns to the Shop")
	SceneRouter.shop()
	await _wait(tree, SHOP)
	await _wait_page(tree, &"customization")
	_check.call(tree.current_scene.get("page") == &"customization" and tree.current_scene.find_child("CustomizeHero", true, false) != null,
		"Shop tab opens the Customize design")
	(tree.current_scene as SafeScreen).handle_back()
	_check.call(await _wait(tree, "res://scenes/main_menu.tscn"), "Back from the Shop tab returns Home")
	SceneRouter.menu()
	await _wait(tree, "res://scenes/main_menu.tscn")


func _wait(tree: SceneTree, path: String) -> bool:
	for attempt: int in range(30):
		if tree.current_scene != null and tree.current_scene.scene_file_path == path:
			await tree.process_frame
			return true
		await tree.process_frame
	return false


func _wait_page(tree: SceneTree, page: StringName) -> void:
	for attempt: int in range(30):
		if tree.current_scene != null and tree.current_scene.get("page") == page:
			return
		await tree.process_frame


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame

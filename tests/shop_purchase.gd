extends RefCounted

## Buys through CosmeticService, the path the shop uses, on an isolated profile.
func run(runner: Node, check: Callable, directory: String) -> void:
	_reload_then_save(check, directory.path_join("cosmetic-reload.json"))
	_legacy_user_data(check, directory)
	var original: SaveStore = SaveService.store
	SaveService.store = SaveStore.new(directory.path_join("shop-purchase.json"))
	var screen := (load("res://scenes/cosmetic_shop.tscn") as PackedScene).instantiate() as SafeScreen
	runner.add_child(screen)
	await runner.get_tree().process_frame
	var offers: Array = CosmeticService.catalog.all_items().filter(func(item: CosmeticDefinition) -> bool:
		return item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE and item.required_player_level <= 1 \
			and item.required_achievement_id.is_empty() and not CosmeticService.owned(item.cosmetic_id))
	offers.sort_custom(func(a: CosmeticDefinition, b: CosmeticDefinition) -> bool: return a.price_sc < b.price_sc)
	var offer: CosmeticDefinition = offers[0] if not offers.is_empty() else null
	if offer != null and CosmeticService.wallet_balance() < offer.price_sc:
		CosmeticService.earn("test-shop-funds", offer.price_sc, "test_grant")
	var before: int = CosmeticService.wallet_balance()
	var result: Dictionary = {}
	if offer != null:
		result = await CosmeticService.purchase(offer.cosmetic_id)
	check.call(offer != null and before >= offer.price_sc and result.get("status") == EconomyService.RESULT_SUCCESS
		and CosmeticService.owned(offer.cosmetic_id) and CosmeticService.wallet_balance() == before - offer.price_sc,
		"shop purchases a coin cosmetic and spends its price %s" % result.get("status"))
	# The first purchase may leave less than 180 SC; this check is about the affordable layout.
	if CosmeticService.wallet_balance() < 180:
		CosmeticService.earn("test-shop-funds-layout", 180 - CosmeticService.wallet_balance(), "test_grant")
	screen.call("_ask_purchase", "theme_sunset", 180)
	var dialog: PurchaseSheet = screen.get("_dialog")
	await runner.get_tree().process_frame
	var card: Rect2 = (dialog.get_child(0).get_child(0) as Control).get_global_rect()
	check.call(dialog.visible and card.position.x >= 0 and card.end.x <= screen.get_viewport_rect().size.x
		and dialog.buy_button.text == tr("COS_BUY_FOR") % 180, "purchase confirmation fits the phone width")
	dialog.hide()
	screen.call("_ask_purchase", "CYBER_COLLECTION", 2820)
	await runner.get_tree().process_frame
	var missing: int = 2820 - CosmeticService.wallet_balance()
	check.call(dialog.visible and not dialog.buy_button.visible and dialog.get_more_button.visible
		and dialog.get("_balance").text == tr("MONETIZATION_INSUFFICIENT_DETAIL") % [
			CosmeticService.wallet_balance(), 2820, missing],
		"unaffordable offers explain the SC shortfall and offer Get More SC")
	dialog.hide()
	var filters: Array[int] = [0, 0]
	_count_shop_filters(screen, filters)
	check.call(filters[0] > 0 and filters[1] == 0,
		"shop purchase buttons keep STOP so touch taps are not stolen by scrolling")
	screen.queue_free()
	await runner.get_tree().process_frame
	SaveService.store = original


func _count_shop_filters(node: Node, filters: Array[int]) -> void:
	if node is BaseButton:
		match (node as BaseButton).mouse_filter:
			Control.MOUSE_FILTER_STOP:
				filters[0] += 1
			Control.MOUSE_FILTER_PASS:
				filters[1] += 1
	for child: Node in node.get_children():
		_count_shop_filters(child, filters)


## A saved profile reloads its section versions as JSON floats; it must stay writable after a restart.
func _reload_then_save(check: Callable, path: String) -> void:
	var section: Dictionary = {"schema_version": 1}
	var first := SaveStore.new(path)
	first.load_data()
	var saved: Error = first.commit_cosmetic_state(section, section)
	var reloaded := SaveStore.new(path)
	var loaded: Error = reloaded.load_data()
	check.call(saved == OK and loaded == OK and reloaded.commit_cosmetic_state(reloaded.cosmetic_payload(),
		reloaded.economy_payload()) == OK, "cosmetic and SC state can be saved again after a restart")


func _legacy_user_data(check: Callable, directory: String) -> void:
	var legacy: String = directory.path_join("rename/ONE SECOND")
	var current: String = directory.path_join("rename/Reflex Rush")
	DirAccess.make_dir_recursive_absolute(legacy)
	FileAccess.open(legacy.path_join("profile.json"), FileAccess.WRITE).store_string("{}")
	var copied: int = SaveService.adopt_legacy_user_data(current, "ONE SECOND")
	var again: int = SaveService.adopt_legacy_user_data(current, "ONE SECOND")
	check.call(copied == 1 and again == 0 and FileAccess.file_exists(current.path_join("profile.json")),
		"renamed desktop builds adopt the ONE SECOND save folder once")

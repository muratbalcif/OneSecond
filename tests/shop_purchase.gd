extends RefCounted

## Buys through CosmeticService, the path the shop uses, on an isolated profile.
func run(runner: Node, check: Callable, directory: String) -> void:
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
	var result: Dictionary = CosmeticService.purchase(offer.cosmetic_id) if offer != null else {}
	check.call(offer != null and before >= offer.price_sc and result.get("status") == EconomyService.RESULT_SUCCESS
		and CosmeticService.owned(offer.cosmetic_id) and CosmeticService.wallet_balance() == before - offer.price_sc,
		"shop purchases a coin cosmetic and spends its price %s" % result.get("status"))
	screen.call("_ask_purchase", "theme_sunset", 180)
	var dialog: ConfirmationDialog = screen.get("_dialog")
	check.call(dialog.visible and dialog.position.x >= 0 and dialog.position.x + dialog.size.x <= screen.get_viewport_rect().size.x,
		"purchase confirmation fits the phone width")
	dialog.hide()
	screen.queue_free()
	await runner.get_tree().process_frame
	SaveService.store = original

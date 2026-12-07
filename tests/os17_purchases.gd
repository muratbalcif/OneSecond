extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var monetization: Node = root.get_node("MonetizationService")
	_check(monetization != null, "monetization autoload is present")
	_check(monetization.purchase_provider != null, "purchase provider is constructed")
	_check(monetization.purchase_provider is DisabledPurchaseProvider or monetization.purchase_provider is AndroidPurchaseProvider,
		"provider is native Android bridge or disabled fallback")
	_check(not monetization.purchase_provider.supports_store() or monetization.purchase_provider is AndroidPurchaseProvider,
		"supports_store is true only with the Android bridge")
	_check(int(monetization.flow_state) >= 0 and int(monetization.flow_state) <= 9,
		"purchase flow starts in a defined readiness state")
	_check(not monetization.product_purchase_available() or monetization.purchase_provider.are_products_ready(),
		"purchase UI stays closed without store product details")

	var catalog: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres")
	_check(catalog != null and catalog.product_ids.size() == 8, "product IDs remain stable")
	_check(catalog.get_product("onesecond_coins_500").coin_amount == 500, "500 SC pack amount is server catalog owned")
	_check(catalog.mock_prices_enabled == false, "mock prices stay disabled")

	var provider := MockPurchaseProvider.new()
	provider.initialize()
	var products: Array[PurchaseResult] = provider.query_products(catalog.product_ids)
	_check(products.all(func(row: PurchaseResult) -> bool: return row.localized_price.is_empty()),
		"mock/fallback providers do not invent localized prices")

	var entitlements := EntitlementService.new({}, func(_p: Dictionary) -> bool: return true)
	var service := PurchaseService.new(provider, catalog, entitlements, func(_t: PurchaseTransaction) -> void: pass)
	service.set_current_profile("player-1")
	var tx := PurchaseTransaction.new()
	tx.request_id = "req"
	tx.transaction_id = "tx-consumable"
	tx.product_id = "onesecond_coins_500"
	tx.local_profile_id = "player-1"
	tx.state = "VERIFIED"
	tx.verification_status = "VERIFIED"
	var result := PurchaseResult.new()
	result.request_id = "req"
	result.transaction_id = "tx-consumable"
	result.product_id = "onesecond_coins_500"
	result.status = "VERIFIED"
	result.verification_status = "VERIFIED"
	_check(not service.handle_verified(result, tx), "consumable without server grant status does not complete locally")
	tx.set_meta("grant_status", "GRANTED")
	_check(service.handle_verified(result, tx), "consumable completes only after server grant")

	var policy := AdEntitlementPolicy.new()
	entitlements.apply_verified(_verified_remove_ads(), catalog.get_product("onesecond_remove_ads"))
	_check(policy.owns_remove_ads(entitlements, "player-1"), "remove ads entitlement is recognized")
	_check(not policy.forced_ads_allowed(entitlements, true, "player-1"), "forced ads stop when remove-ads is owned")

	_check(DisabledPurchaseProvider.new().supports_store() == false, "unsupported platforms keep disabled store fallback")
	_check(FileAccess.file_exists("res://ui/cosmetics/purchase_sheet.gd"), "purchase sheet keeps Get More SC integration")
	_check(FileAccess.file_exists("res://services/monetization/android_purchase_provider.gd"), "Android purchase provider is present")
	_check(FileAccess.file_exists("res://services/monetization/mzg_purchase_client.gd"), "MZG purchase client is present")
	service.dispose()
	provider.dispose()
	print("OS-17 purchases: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verified_remove_ads() -> PurchaseTransaction:
	var tx := PurchaseTransaction.new()
	tx.transaction_id = "remove-ads-1"
	tx.product_id = "onesecond_remove_ads"
	tx.local_profile_id = "player-1"
	tx.state = "VERIFIED"
	tx.verification_status = "VERIFIED"
	return tx


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

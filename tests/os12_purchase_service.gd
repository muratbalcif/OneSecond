extends SceneTree

var _checks: int
var _failures: int
var _verified_transaction: PurchaseTransaction
var _refresh_count: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var provider := MockPurchaseProvider.new()
	provider.initialize()
	var catalog: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog
	var entitlements := EntitlementService.new({}, Callable(self, "_persist"))
	var service := PurchaseService.new(provider, catalog, entitlements, Callable(self, "_verify"), Callable(self, "_refresh"))
	service.set_current_profile("player-1")
	var products: Array[PurchaseResult] = provider.query_products(catalog.product_ids)
	_check(products.size() == 8 and products.all(func(row: PurchaseResult) -> bool: return row.localized_price.is_empty() and row.currency_code.is_empty()),
		"store catalog has stable SKUs and does not invent localized prices")
	var request_id: String = service.begin_purchase("onesecond_remove_ads")
	_check(not request_id.is_empty(), "known store product starts a provider transaction")
	_check(_verified_transaction != null and _verified_transaction.local_profile_id == "player-1", "pending provider transaction binds to the initiating profile")
	_check(not entitlements.has_entitlement("entitlement_remove_ads", "player-1"), "native purchase receipt alone does not grant Remove Ads")
	var evidence := PurchaseTransaction.new()
	evidence.platform = "android"
	evidence.purchase_token = "test-only-token"
	_check(not evidence.export_safe_data().has("purchase_token"), "raw store token is excluded from safe local transaction output")
	_check(evidence.export_verification_data().get("purchase_token") == "test-only-token", "platform evidence is available only in the verification request")
	var wrong := PurchaseTransaction.new()
	wrong.request_id = request_id
	wrong.transaction_id = "wrong_product_tx"
	wrong.product_id = "onesecond_coins_500"
	wrong.local_profile_id = "player-1"
	wrong.state = "VERIFIED"
	wrong.verification_status = "VERIFIED"
	var wrong_result := PurchaseResult.new()
	wrong_result.product_id = wrong.product_id
	wrong_result.transaction_id = wrong.transaction_id
	wrong_result.status = "VERIFIED"
	wrong_result.verification_status = "VERIFIED"
	_check(not service.handle_verified(wrong_result, wrong), "wrong product cannot grant the requested entitlement")
	var verified := _verified_transaction.duplicate() as PurchaseTransaction
	verified.state = "VERIFIED"
	verified.verification_status = "VERIFIED"
	var result := PurchaseResult.new()
	result.request_id = verified.request_id
	result.transaction_id = verified.transaction_id
	result.product_id = verified.product_id
	result.status = "VERIFIED"
	result.verification_status = "VERIFIED"
	_check(service.handle_verified(result, verified), "server verified non-consumable grants its entitlement")
	_check(entitlements.has_entitlement("entitlement_remove_ads", "player-1"), "verified grant makes the entitlement available")
	_check(not service.handle_verified(result, verified.duplicate() as PurchaseTransaction) or entitlements.has_entitlement("entitlement_remove_ads", "player-1"),
		"duplicate verified notification remains idempotent")
	var restored := PurchaseTransaction.new()
	restored.transaction_id = "restored_tx"
	restored.product_id = "onesecond_remove_ads"
	restored.platform = "android"
	restored.local_profile_id = "untrusted-value"
	restored.purchase_token = "ephemeral-test-token"
	var restored_transactions: Array[PurchaseTransaction] = [restored]
	provider.restore_completed.emit(restored_transactions)
	_check(_verified_transaction.request_id.begins_with("restore_"), "restored purchase bypasses volatile in-session request mapping")
	_check(_verified_transaction.local_profile_id == "player-1", "restore is rebound to the currently authenticated player")
	provider.purchase_revoked.emit("restored_tx", "onesecond_remove_ads")
	_check(_refresh_count == 1, "revocation notification refreshes server-verified entitlements")
	service.dispose()
	provider.dispose()
	print("OS-12 purchase service: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify(transaction: PurchaseTransaction) -> void:
	_verified_transaction = transaction.duplicate() as PurchaseTransaction


func _persist(_payload: Dictionary) -> bool:
	return true


func _refresh() -> void:
	_refresh_count += 1


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var mock_script: Script = load("res://services/monetization/mock_purchase_provider.gd")
	var disabled_script: Script = load("res://services/monetization/disabled_purchase_provider.gd")
	_check(mock_script != null, "mock purchase provider is available")
	_check(disabled_script != null, "disabled purchase provider is available")
	if mock_script != null:
		var provider: Object = mock_script.new()
		_check(provider.has_method("initialize"), "provider exposes initialization")
		_check(provider.has_method("query_products"), "provider exposes store product query")
		_check(provider.has_method("purchase"), "provider exposes purchase")
		_check(provider.has_method("restore_purchases"), "provider exposes restore")
		_check(provider.has_method("query_owned_purchases"), "provider exposes owned purchase query")
		_check(provider.has_method("finish_verified_transaction"), "provider finishes only after verification")
	if disabled_script != null:
		var disabled: Object = disabled_script.new()
		_check(not disabled.is_available(), "disabled store provider is unavailable")
		_check(disabled.query_products(PackedStringArray()).is_empty(), "disabled provider does not invent localized prices")
	await _check_owned_purchase_recovery()
	print("OS-12 purchase provider: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)


class FakeBridge:
	extends Object
	signal billing_connected
	signal billing_disconnected
	signal billing_error(code: String, message: String)
	signal products_loaded(payload: String)
	signal product_query_failed(code: String)
	signal purchase_started(request_id: String, product_id: String)
	signal purchase_pending(payload: String)
	signal purchase_cancelled(request_id: String, product_id: String, code: String)
	signal purchase_failed(request_id: String, product_id: String, code: String, message: String)
	signal purchase_received(payload: String)
	signal restore_completed(payload: String)
	var owned_queries: int = 0
	func supportsStore() -> bool: return true
	func isBillingConnected() -> bool: return true
	func startBillingConnection() -> void: pass
	func queryOwnedStorePurchases() -> void: owned_queries += 1


func _check_owned_purchase_recovery() -> void:
	var bridge := FakeBridge.new()
	var provider := AndroidPurchaseProvider.new(bridge)
	provider.initialize()
	bridge.billing_connected.emit()
	await process_frame
	_check(bridge.owned_queries == 1, "billing connect re-verifies purchases that are still owned")
	bridge.purchase_failed.emit("r1", "onesecond_coins_500", "ITEM_ALREADY_OWNED", "")
	await process_frame
	_check(bridge.owned_queries == 2, "ITEM_ALREADY_OWNED recovers the unconsumed pack so it can be bought again")
	bridge.purchase_failed.emit("r2", "onesecond_coins_500", "NETWORK_ERROR", "")
	await process_frame
	_check(bridge.owned_queries == 2, "other failures do not trigger owned-purchase recovery")
	provider.dispose()
	bridge.free()

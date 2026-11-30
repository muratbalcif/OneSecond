extends SceneTree

var _checks: int
var _failures: int
var _persisted: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var entitlements := EntitlementService.new({}, _persist.bind(_persisted))
	var product: PurchaseProduct = (load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog).get_product("onesecond_remove_ads")
	var transaction := PurchaseTransaction.new()
	transaction.request_id = "purchase_request_01"
	transaction.transaction_id = "store_transaction_01"
	transaction.product_id = "onesecond_remove_ads"
	transaction.local_profile_id = "player-1"
	transaction.state = "PENDING"
	transaction.verification_status = "PENDING"
	_check(not entitlements.apply_verified(transaction, product), "pending transaction cannot grant an entitlement")
	transaction.state = "PENDING"
	transaction.verification_status = "PENDING"
	_check(not entitlements.apply_verified(transaction, product), "unverified transaction cannot grant an entitlement")
	transaction.state = "VERIFIED"
	transaction.verification_status = "VERIFIED"
	_check(entitlements.apply_verified(transaction, product), "verified product grants the mapped entitlement")
	_check(entitlements.has_entitlement("entitlement_remove_ads"), "verified Remove Ads ownership is queryable")
	_check(entitlements.apply_verified(transaction, product), "duplicate verified transaction is idempotent")
	_check(_persisted.size() == 1, "duplicate transaction does not persist a second grant")
	var conflicting := transaction.duplicate() as PurchaseTransaction
	conflicting.product_id = "onesecond_supporter_pack"
	var supporter: PurchaseProduct = (load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog).get_product("onesecond_supporter_pack")
	_check(not entitlements.apply_verified(conflicting, supporter), "transaction ID cannot be replayed for a different product")
	var second_source := transaction.duplicate() as PurchaseTransaction
	second_source.transaction_id = "store_transaction_02"
	second_source.product_id = "onesecond_supporter_pack"
	_check(entitlements.apply_verified(second_source, supporter), "independent verified product can share an entitlement")
	_check(entitlements.revoke_verified(transaction.transaction_id), "verified refund/revocation removes its entitlement")
	_check(not entitlements.apply_verified(transaction, product), "revoked transaction cannot be replayed to restore ownership")
	_check(entitlements.has_entitlement("entitlement_remove_ads"), "another active transaction preserves a shared entitlement")
	_check(entitlements.revoke_verified(second_source.transaction_id), "second verified refund removes its entitlements")
	_check(not entitlements.has_entitlement("entitlement_remove_ads"), "revoked entitlement is no longer active")
	print("OS-12 entitlements: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _persist(payload: Dictionary, snapshots: Array[Dictionary]) -> bool:
	snapshots.append(payload.duplicate(true))
	return true


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

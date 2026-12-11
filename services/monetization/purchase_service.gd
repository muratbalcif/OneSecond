class_name PurchaseService
extends RefCounted

signal catalog_changed(products: Array[PurchaseResult])
signal purchase_state_changed(request_id: String, status: String)
signal entitlement_refresh_requested

var _provider: PurchaseProvider
var _catalog: MonetizationProductCatalog
var _entitlements: EntitlementService
var _verify: Callable
var _refresh_entitlements: Callable
var _current_profile_id: String = ""
var _requests: Dictionary[String, Dictionary] = {}
var _products_callable: Callable


func _init(provider: PurchaseProvider, catalog: MonetizationProductCatalog, entitlements: EntitlementService,
		verify_handler: Callable, refresh_entitlements: Callable = Callable()) -> void:
	_provider = provider
	_catalog = catalog
	_entitlements = entitlements
	_verify = verify_handler
	_refresh_entitlements = refresh_entitlements
	if _provider != null:
		_products_callable = func(products: Array[PurchaseResult]) -> void: catalog_changed.emit(products)
		_provider.products_loaded.connect(_products_callable)
		_provider.purchase_started.connect(_on_purchase_started)
		_provider.purchase_pending.connect(_on_pending)
		_provider.purchase_cancelled.connect(_on_cancelled)
		_provider.purchase_failed.connect(_on_failed)
		_provider.purchase_received.connect(_on_purchase_received)
		_provider.purchase_verified.connect(_on_purchase_verified)
		_provider.restore_completed.connect(_on_restore_completed)
		_provider.purchase_revoked.connect(_on_purchase_revoked)


func set_current_profile(profile_id: String) -> void:
	_current_profile_id = profile_id


func query_catalog() -> void:
	# A native store remembers the ids before billing connects and queries them once it does.
	if _provider == null or _catalog == null or not (_provider.is_available() or _provider.supports_store()):
		return
	_provider.query_products(_catalog.product_ids)


func begin_purchase(product_id: String) -> String:
	if _provider == null or not _provider.is_available() or _catalog == null or _catalog.get_product(product_id) == null \
			or _current_profile_id.is_empty():
		return ""
	var request_id: String = "purchase_%s_%d" % [product_id, Time.get_ticks_usec()]
	_requests[request_id] = {"product_id": product_id, "profile_id": _current_profile_id}
	_provider.purchase(product_id, request_id)
	return request_id


func restore_purchases() -> void:
	if _provider != null and _provider.is_available():
		_provider.restore_purchases()


func dispose() -> void:
	if _provider != null:
		if _provider.products_loaded.is_connected(_products_callable): _provider.products_loaded.disconnect(_products_callable)
		if _provider.purchase_started.is_connected(_on_purchase_started): _provider.purchase_started.disconnect(_on_purchase_started)
		if _provider.purchase_pending.is_connected(_on_pending): _provider.purchase_pending.disconnect(_on_pending)
		if _provider.purchase_cancelled.is_connected(_on_cancelled): _provider.purchase_cancelled.disconnect(_on_cancelled)
		if _provider.purchase_failed.is_connected(_on_failed): _provider.purchase_failed.disconnect(_on_failed)
		if _provider.purchase_received.is_connected(_on_purchase_received): _provider.purchase_received.disconnect(_on_purchase_received)
		if _provider.purchase_verified.is_connected(_on_purchase_verified): _provider.purchase_verified.disconnect(_on_purchase_verified)
		if _provider.restore_completed.is_connected(_on_restore_completed): _provider.restore_completed.disconnect(_on_restore_completed)
		if _provider.purchase_revoked.is_connected(_on_purchase_revoked): _provider.purchase_revoked.disconnect(_on_purchase_revoked)
	_provider = null
	_catalog = null
	_entitlements = null
	_verify = Callable()
	_refresh_entitlements = Callable()
	_products_callable = Callable()
	_requests.clear()


func handle_verified(result: PurchaseResult, transaction: PurchaseTransaction) -> bool:
	if result == null or transaction == null or result.status != "VERIFIED" \
			or result.verification_status != "VERIFIED" or transaction.verification_status != "VERIFIED" \
			or transaction.state != "VERIFIED" or transaction.local_profile_id != _current_profile_id:
		return false
	var product: PurchaseProduct = _catalog.get_product(transaction.product_id) if _catalog != null else null
	if product == null or result.product_id != product.product_id or transaction.transaction_id != result.transaction_id:
		return false
	if product.product_type == "NON_CONSUMABLE":
		if _entitlements == null or not _entitlements.apply_verified(transaction, product):
			return false
		_provider.finish_verified_transaction(str(transaction.get_meta("store_transaction_id", transaction.transaction_id)))
		_requests.erase(transaction.request_id)
		return true
	if product.product_type == "CONSUMABLE":
		# Wallet credit is server-authoritative (MZG → Reflex Rush grant). Locally we only
		# mark the request complete once verification_status is VERIFIED with a granted wallet sync.
		if transaction.get_meta("grant_status", "") != "GRANTED":
			return false
		_provider.finish_verified_transaction(str(transaction.get_meta("store_transaction_id", transaction.transaction_id)))
		_requests.erase(transaction.request_id)
		return true
	return false


func _on_purchase_started(request_id: String, product_id: String) -> void:
	purchase_state_changed.emit(request_id, "PENDING")


func _on_pending(result: PurchaseResult) -> void:
	purchase_state_changed.emit(result.request_id, "PENDING")


func _on_cancelled(result: PurchaseResult) -> void:
	purchase_state_changed.emit(result.request_id, "CANCELLED")


func _on_failed(result: PurchaseResult) -> void:
	purchase_state_changed.emit(result.request_id, "FAILED")


func _on_purchase_received(transaction: PurchaseTransaction) -> void:
	if transaction == null or not _requests.has(transaction.request_id) \
			or transaction.product_id != _requests[transaction.request_id].get("product_id") \
			or _requests[transaction.request_id].get("profile_id") != _current_profile_id or not _verify.is_valid():
		purchase_state_changed.emit(transaction.request_id if transaction != null else "", "REJECTED")
		return
	transaction.local_profile_id = _current_profile_id
	_verify.call(transaction)


func _on_purchase_verified(result: PurchaseResult) -> void:
	purchase_state_changed.emit(result.request_id, "VERIFIED" if result.status == "VERIFIED" else result.status)


func _on_restore_completed(transactions: Array[PurchaseTransaction]) -> void:
	if _current_profile_id.is_empty() or not _verify.is_valid():
		return
	for transaction: PurchaseTransaction in transactions:
		if transaction == null:
			continue
		if transaction.request_id.is_empty():
			transaction.request_id = "restore_%d" % Time.get_ticks_usec()
		transaction.local_profile_id = _current_profile_id
		transaction.state = "PENDING"
		transaction.verification_status = "PENDING"
		_verify.call(transaction)


func _on_purchase_revoked(_transaction_id: String, _product_id: String) -> void:
	if _current_profile_id.is_empty():
		return
	if _refresh_entitlements.is_valid():
		_refresh_entitlements.call()
	else:
		entitlement_refresh_requested.emit()

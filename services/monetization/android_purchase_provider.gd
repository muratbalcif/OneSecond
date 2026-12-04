class_name AndroidPurchaseProvider
extends PurchaseProvider

## Bridges OneSecondMonetization Play Billing APIs. Never fabricates prices.

const SINGLETON: String = "OneSecondMonetization"

var _bridge: Object
var _catalog_ids: PackedStringArray = PackedStringArray()


static func available() -> bool:
	if not Engine.has_singleton(SINGLETON):
		return false
	var bridge: Object = Engine.get_singleton(SINGLETON)
	return bridge != null and bool(bridge.call("supportsStore"))


func _init(bridge: Object = null) -> void:
	_bridge = bridge if bridge != null else Engine.get_singleton(SINGLETON) if available() else null
	if _bridge == null:
		return
	_bridge.connect("billing_connected", _on_connected, CONNECT_DEFERRED)
	_bridge.connect("billing_disconnected", _on_disconnected, CONNECT_DEFERRED)
	_bridge.connect("billing_error", _on_billing_error, CONNECT_DEFERRED)
	_bridge.connect("products_loaded", _on_products_loaded, CONNECT_DEFERRED)
	_bridge.connect("product_query_failed", _on_product_query_failed, CONNECT_DEFERRED)
	_bridge.connect("purchase_started", _on_purchase_started, CONNECT_DEFERRED)
	_bridge.connect("purchase_pending", _on_purchase_pending, CONNECT_DEFERRED)
	_bridge.connect("purchase_cancelled", _on_purchase_cancelled, CONNECT_DEFERRED)
	_bridge.connect("purchase_failed", _on_purchase_failed, CONNECT_DEFERRED)
	_bridge.connect("purchase_received", _on_purchase_received, CONNECT_DEFERRED)
	_bridge.connect("restore_completed", _on_restore_completed, CONNECT_DEFERRED)


func initialize() -> void:
	if _bridge == null:
		_initialized = false
		return
	_initialized = true
	_bridge.call("startBillingConnection")


func supports_store() -> bool:
	return _bridge != null and bool(_bridge.call("supportsStore"))


func is_available() -> bool:
	return _initialized and supports_store() and store_ready


func query_products(product_ids: PackedStringArray) -> Array[PurchaseResult]:
	_catalog_ids = product_ids.duplicate()
	if not is_available():
		return []
	_bridge.call("queryStoreProducts", ",".join(product_ids))
	return []


func purchase(product_id: String, request_id: String) -> void:
	if not is_available() or product_id.is_empty() or request_id.is_empty():
		var failed := PurchaseResult.new()
		failed.product_id = product_id
		failed.request_id = request_id
		failed.status = "FAILED"
		failed.error_code = "STORE_NOT_READY"
		purchase_failed.emit(failed)
		return
	_bridge.call("purchaseProduct", product_id, request_id)


func restore_purchases() -> void:
	if is_available():
		_bridge.call("restoreStorePurchases")
	else:
		restore_completed.emit([])


func query_owned_purchases() -> void:
	if is_available():
		_bridge.call("queryOwnedStorePurchases")
	else:
		restore_completed.emit([])


func finish_verified_transaction(transaction_id: String) -> void:
	if _bridge != null:
		_bridge.call("finishVerifiedStoreTransaction", transaction_id)


func dispose() -> void:
	_initialized = false
	store_ready = false
	products_ready = false
	_bridge = null
	super.dispose()


func _on_connected() -> void:
	store_ready = true
	if not _catalog_ids.is_empty():
		query_products(_catalog_ids)


func _on_disconnected() -> void:
	store_ready = false
	products_ready = false


func _on_billing_error(code: String, _message: String) -> void:
	product_query_failed.emit(code)


func _on_products_loaded(payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	var results: Array[PurchaseResult] = []
	if parsed is Array:
		for row: Variant in parsed:
			if not row is Dictionary:
				continue
			var item := PurchaseResult.new()
			item.product_id = str(row.get("product_id", ""))
			item.status = str(row.get("status", "UNAVAILABLE"))
			item.localized_price = str(row.get("localized_price", ""))
			item.currency_code = str(row.get("currency_code", ""))
			item.price_amount_micros = int(row.get("price_amount_micros", 0))
			results.append(item)
	products_ready = false
	for row: PurchaseResult in results:
		if row.status == "AVAILABLE" and not row.localized_price.is_empty():
			products_ready = true
			break
	products_loaded.emit(results)


func _on_product_query_failed(code: String) -> void:
	products_ready = false
	product_query_failed.emit(code)


func _on_purchase_started(request_id: String, product_id: String) -> void:
	purchase_started.emit(request_id, product_id)


func _on_purchase_pending(payload: String) -> void:
	var result := _result_from_json(payload)
	result.status = "PENDING"
	purchase_pending.emit(result)


func _on_purchase_cancelled(request_id: String, product_id: String, code: String) -> void:
	var result := PurchaseResult.new()
	result.request_id = request_id
	result.product_id = product_id
	result.status = "CANCELLED"
	result.error_code = code
	purchase_cancelled.emit(result)


func _on_purchase_failed(request_id: String, product_id: String, code: String, _message: String) -> void:
	var result := PurchaseResult.new()
	result.request_id = request_id
	result.product_id = product_id
	result.status = "FAILED"
	result.error_code = code
	purchase_failed.emit(result)


func _on_purchase_received(payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	if not parsed is Dictionary:
		return
	var transaction := PurchaseTransaction.new()
	transaction.request_id = str(parsed.get("request_id", ""))
	transaction.transaction_id = str(parsed.get("transaction_id", ""))
	transaction.product_id = str(parsed.get("product_id", ""))
	transaction.platform = "android"
	transaction.purchase_token = str(parsed.get("purchase_token", ""))
	transaction.state = "PENDING"
	transaction.verification_status = "PENDING"
	purchase_received.emit(transaction)


func _on_restore_completed(payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	var transactions: Array[PurchaseTransaction] = []
	if parsed is Array:
		for row: Variant in parsed:
			if not row is Dictionary:
				continue
			if bool(row.get("pending", false)):
				continue
			var transaction := PurchaseTransaction.new()
			transaction.transaction_id = str(row.get("transaction_id", ""))
			transaction.product_id = str(row.get("product_id", ""))
			transaction.platform = "android"
			transaction.purchase_token = str(row.get("purchase_token", ""))
			transaction.state = "PENDING"
			transaction.verification_status = "PENDING"
			transactions.append(transaction)
	restore_completed.emit(transactions)


func _result_from_json(payload: String) -> PurchaseResult:
	var parsed: Variant = JSON.parse_string(payload)
	var result := PurchaseResult.new()
	if parsed is Dictionary:
		result.request_id = str(parsed.get("request_id", ""))
		result.transaction_id = str(parsed.get("transaction_id", ""))
		result.product_id = str(parsed.get("product_id", ""))
		result.status = "PENDING" if bool(parsed.get("pending", false)) else "PURCHASED"
	return result

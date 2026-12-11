class_name AndroidPurchaseProvider
extends PurchaseProvider

## Bridges OneSecondMonetization store APIs (Play Billing on Android, StoreKit 2 on iOS). Never fabricates prices.

const SINGLETON: String = "OneSecondMonetization"
## Automatic retries after a billing/product failure (1, 2, 4, 8, 16, 32 s); resume and manual retry reset it.
const MAX_AUTO_RETRIES: int = 6

var _bridge: Object
var _catalog_ids: PackedStringArray = PackedStringArray()
var _retry_attempt: int = 0
var _retry_scheduled: bool = false
var _query_in_flight: bool = false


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
		last_error = "NO_STORE"
		return
	_initialized = true
	_log("initialize: starting billing connection")
	_bridge.call("startBillingConnection")


func refresh() -> void:
	if _bridge == null or not _initialized:
		return
	_retry_attempt = 0
	_reconnect_or_query()


func _reconnect_or_query() -> void:
	if _bridge == null or not _initialized:
		return
	if not store_ready or not bool(_bridge.call("isBillingConnected")):
		_log("refresh: billing not connected, reconnecting")
		_bridge.call("startBillingConnection")
	elif not products_ready and not _catalog_ids.is_empty():
		_log("refresh: re-querying %d products" % _catalog_ids.size())
		query_products(_catalog_ids)


func supports_store() -> bool:
	return _bridge != null and bool(_bridge.call("supportsStore"))


func is_available() -> bool:
	return _initialized and supports_store() and store_ready


func query_products(product_ids: PackedStringArray) -> Array[PurchaseResult]:
	_catalog_ids = product_ids.duplicate()
	if not is_available() or _query_in_flight:
		return []
	_query_in_flight = true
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
	_retry_scheduled = false
	store_ready = false
	products_ready = false
	_bridge = null
	super.dispose()


func _on_connected() -> void:
	store_ready = true
	last_error = ""
	_log("billing connected; catalog ids=%d" % _catalog_ids.size())
	readiness_changed.emit()
	if not _catalog_ids.is_empty() and not products_ready:
		query_products(_catalog_ids)
	# Purchases paid while the app was closed, or granted but not yet consumed, are still owned: re-verify them.
	query_owned_purchases()


func _on_disconnected() -> void:
	store_ready = false
	products_ready = false
	_query_in_flight = false
	last_error = "BILLING_DISCONNECTED"
	# The bridge reconnects on its own; the backoff retry covers a reconnect that fails.
	_log("billing disconnected")
	readiness_changed.emit()


func _on_billing_error(code: String, message: String) -> void:
	store_ready = false
	products_ready = false
	_query_in_flight = false
	last_error = code if not code.is_empty() else "BILLING_ERROR"
	_log("billing setup failed: %s %s" % [last_error, message])
	readiness_changed.emit()
	product_query_failed.emit(last_error)
	_schedule_retry()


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
	_query_in_flight = false
	products_ready = false
	var priced: int = 0
	for row: PurchaseResult in results:
		if row.status == "AVAILABLE" and not row.localized_price.is_empty():
			priced += 1
	products_ready = priced > 0
	var missing: PackedStringArray = PackedStringArray()
	for product_id: String in _catalog_ids:
		if not results.any(func(row: PurchaseResult) -> bool: return row.product_id == product_id):
			missing.append(product_id)
	_log("products loaded: %d returned, %d priced, missing=%s" % [results.size(), priced, ",".join(missing)])
	if products_ready:
		last_error = ""
		_retry_attempt = 0
	else:
		# An empty answer (products not active in Play Console yet, or a tester account missing) is not final.
		last_error = "NO_PRODUCTS"
		_schedule_retry()
	readiness_changed.emit()
	products_loaded.emit(results)


func _on_product_query_failed(code: String) -> void:
	_query_in_flight = false
	products_ready = false
	last_error = code if not code.is_empty() else "PRODUCT_QUERY_FAILED"
	_log("product query failed: %s" % last_error)
	readiness_changed.emit()
	product_query_failed.emit(last_error)
	_schedule_retry()


func _schedule_retry() -> void:
	if _retry_scheduled or _retry_attempt >= MAX_AUTO_RETRIES or _bridge == null or not _initialized:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var delay: float = pow(2.0, float(_retry_attempt))
	_retry_attempt += 1
	_retry_scheduled = true
	_log("retry %d/%d in %.0fs (%s)" % [_retry_attempt, MAX_AUTO_RETRIES, delay, last_error])
	tree.create_timer(delay).timeout.connect(func() -> void:
		_retry_scheduled = false
		_reconnect_or_query())


func _log(message: String) -> void:
	print("[IAP] ", message)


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
	if code == "ITEM_ALREADY_OWNED":
		# An earlier pack is still unconsumed; verifying it lets the server grant/consume so it can be bought again.
		query_owned_purchases()


func _on_purchase_received(payload: String) -> void:
	var parsed: Variant = JSON.parse_string(payload)
	if not parsed is Dictionary:
		return
	var transaction := PurchaseTransaction.new()
	transaction.request_id = str(parsed.get("request_id", ""))
	transaction.transaction_id = str(parsed.get("transaction_id", ""))
	transaction.product_id = str(parsed.get("product_id", ""))
	transaction.platform = "ios" if OS.has_feature("ios") else "android"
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
			transaction.platform = "ios" if OS.has_feature("ios") else "android"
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

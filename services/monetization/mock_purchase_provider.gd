class_name MockPurchaseProvider
extends PurchaseProvider

var _pending: Dictionary[String, PurchaseTransaction] = {}


func initialize() -> void:
	_initialized = true


func is_available() -> bool:
	return _initialized


func query_products(product_ids: PackedStringArray) -> Array[PurchaseResult]:
	var results: Array[PurchaseResult] = []
	for product_id: String in product_ids:
		var result := PurchaseResult.new()
		result.product_id = product_id
		result.status = "AVAILABLE"
		# Deliberately do not fabricate price or currency for mock products.
		results.append(result)
	products_loaded.emit(results)
	return results


func purchase(product_id: String, request_id: String) -> void:
	if not _initialized or product_id.is_empty() or request_id.is_empty():
		var failed := PurchaseResult.new()
		failed.request_id = request_id
		failed.product_id = product_id
		failed.status = "FAILED"
		failed.error_code = "INVALID_REQUEST"
		purchase_failed.emit(failed)
		return
	var transaction := PurchaseTransaction.new()
	transaction.request_id = request_id
	transaction.transaction_id = "mock_%s" % request_id
	transaction.product_id = product_id
	transaction.platform = "mock"
	transaction.environment = "test"
	transaction.state = "PENDING"
	_pending[transaction.transaction_id] = transaction
	purchase_started.emit(request_id, product_id)
	purchase_received.emit(transaction)


func restore_purchases() -> void:
	var transactions: Array[PurchaseTransaction] = []
	restore_completed.emit(transactions)


func query_owned_purchases() -> void:
	var transactions: Array[PurchaseTransaction] = []
	for transaction: PurchaseTransaction in _pending.values():
		transactions.append(transaction)
	restore_completed.emit(transactions)


func finish_verified_transaction(transaction_id: String) -> void:
	_pending.erase(transaction_id)


func dispose() -> void:
	_pending.clear()
	_initialized = false

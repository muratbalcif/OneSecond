class_name DisabledPurchaseProvider
extends PurchaseProvider


func initialize() -> void:
	_initialized = false


func is_available() -> bool:
	return false


func query_products(_product_ids: PackedStringArray) -> Array[PurchaseResult]:
	return []


func purchase(product_id: String, request_id: String) -> void:
	var result := PurchaseResult.new()
	result.product_id = product_id
	result.request_id = request_id
	result.status = "UNAVAILABLE"
	result.error_code = "STORE_PROVIDER_DISABLED"
	purchase_failed.emit(result)


func restore_purchases() -> void:
	restore_completed.emit([])


func query_owned_purchases() -> void:
	restore_completed.emit([])


func finish_verified_transaction(_transaction_id: String) -> void:
	pass

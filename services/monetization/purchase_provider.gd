class_name PurchaseProvider
extends RefCounted

signal products_loaded(products: Array[PurchaseResult])
signal product_query_failed(error_code: String)
signal purchase_started(request_id: String, product_id: String)
signal purchase_pending(result: PurchaseResult)
signal purchase_cancelled(result: PurchaseResult)
signal purchase_failed(result: PurchaseResult)
signal purchase_received(transaction: PurchaseTransaction)
signal purchase_verified(result: PurchaseResult)
signal purchase_completed(transaction: PurchaseTransaction)
signal purchase_revoked(transaction_id: String, product_id: String)
signal restore_completed(transactions: Array[PurchaseTransaction])
## Store connection or catalog readiness changed (connect, disconnect, products, errors).
signal readiness_changed

var _initialized: bool
## Native billing client connected (distinct from product catalog availability).
var store_ready: bool = false
## At least one ProductDetails row loaded from the store.
var products_ready: bool = false
## Last store-side failure code (BILLING_UNAVAILABLE, NO_PRODUCTS, ...); empty when healthy.
var last_error: String = ""


func initialize() -> void:
	push_error("PurchaseProvider.initialize must be implemented by a provider")


## True only when a supported native store bridge is present for this platform.
func supports_store() -> bool:
	return false


func is_available() -> bool:
	return false


## Reconnect or re-query after a failure, app resume or a manual retry. No-op by default.
func refresh() -> void:
	pass


func is_store_ready() -> bool:
	return store_ready


func are_products_ready() -> bool:
	return products_ready


func query_products(_product_ids: PackedStringArray) -> Array[PurchaseResult]:
	return []


func purchase(_product_id: String, _request_id: String) -> void:
	push_error("PurchaseProvider.purchase must be implemented by a provider")


func restore_purchases() -> void:
	push_error("PurchaseProvider.restore_purchases must be implemented by a provider")


func query_owned_purchases() -> void:
	push_error("PurchaseProvider.query_owned_purchases must be implemented by a provider")


func finish_verified_transaction(_transaction_id: String) -> void:
	push_error("PurchaseProvider.finish_verified_transaction must be implemented by a provider")


func dispose() -> void:
	_initialized = false

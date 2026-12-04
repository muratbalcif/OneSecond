class_name PurchaseResult
extends Resource

@export var request_id: String = ""
@export var transaction_id: String = ""
@export var product_id: String = ""
@export var status: String = "UNAVAILABLE"
@export var localized_price: String = ""
@export var currency_code: String = ""
@export var price_amount_micros: int = 0
@export var verification_status: String = "PENDING"
@export var error_code: String = ""

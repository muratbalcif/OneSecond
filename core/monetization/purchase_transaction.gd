class_name PurchaseTransaction
extends Resource

@export var request_id: String = ""
@export var transaction_id: String = ""
@export var original_transaction_id: String = ""
@export var product_id: String = ""
@export var platform: String = ""
@export var environment: String = ""
@export var local_profile_id: String = ""
@export var state: String = "PENDING"
@export var verification_status: String = "PENDING"


func export_safe_data() -> Dictionary:
	return {"request_id": request_id, "transaction_id": transaction_id, "original_transaction_id": original_transaction_id,
		"product_id": product_id, "platform": platform, "environment": environment, "local_profile_id": local_profile_id,
		"state": state, "verification_status": verification_status}

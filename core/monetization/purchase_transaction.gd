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
# Ephemeral provider evidence; never included in local save serialization or export_safe_data().
var purchase_token: String = ""
var signed_transaction: String = ""


func export_safe_data() -> Dictionary:
	return {"request_id": request_id, "transaction_id": transaction_id, "original_transaction_id": original_transaction_id,
		"product_id": product_id, "platform": platform, "environment": environment, "local_profile_id": local_profile_id,
		"state": state, "verification_status": verification_status}


func export_verification_data() -> Dictionary:
	var result: Dictionary = export_safe_data()
	if platform == "android" and not purchase_token.is_empty():
		result["purchase_token"] = purchase_token
	elif platform == "ios" and not signed_transaction.is_empty():
		result["signed_transaction"] = signed_transaction
	return result

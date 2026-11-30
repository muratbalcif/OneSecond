class_name CurrencyTransaction
extends RefCounted

const TYPES: Array[String] = ["EARN", "SPEND", "REFUND", "ADJUSTMENT"]
const STATES: Array[String] = ["LOCAL_ONLY", "SYNC_PENDING", "SERVER_CONFIRMED", "SYNC_CONFLICT"]

var transaction_id: String
var player_id: String
var currency_code: String = "SC"
var transaction_type: String
var amount: int
var source_type: String
var source_id: String
var created_at: int
var schema_version: int = 1
var synchronization_status: String = "LOCAL_ONLY"
var repeatable: bool = false
var utc_day: String = ""


func to_dictionary() -> Dictionary:
	return {
		"transaction_id": transaction_id,
		"player_id": player_id,
		"currency_code": currency_code,
		"transaction_type": transaction_type,
		"amount": amount,
		"source_type": source_type,
		"source_id": source_id,
		"created_at": created_at,
		"schema_version": schema_version,
		"synchronization_status": synchronization_status,
		"repeatable": repeatable,
		"utc_day": utc_day,
	}

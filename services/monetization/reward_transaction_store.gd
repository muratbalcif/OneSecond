class_name RewardTransactionStore
extends RefCounted

const SCHEMA_VERSION: int = 1
const ALLOWED_FIELDS: Array[String] = [
	"state", "provider_transaction_id", "verification_status", "grant_status", "updated_at_utc",
]

var _transactions: Dictionary[String, Dictionary] = {}
var _persist_callback: Callable


func _init(payload: Dictionary = {}, persist_callback: Callable = Callable()) -> void:
	_persist_callback = persist_callback
	if payload.get("schema_version") != SCHEMA_VERSION:
		return
	var rows: Variant = payload.get("transactions", [])
	if not rows is Array:
		return
	for row: Variant in rows:
		if row is Dictionary and _valid_row(row):
			_transactions[str(row["request_id"])] = row.duplicate(true)


func create(transaction: RewardTransaction) -> bool:
	if transaction == null or transaction.request_id.is_empty() or transaction.reward_transaction_id.is_empty():
		return false
	if _transactions.has(transaction.request_id):
		return false
	var row: Dictionary = {
		"reward_transaction_id": transaction.reward_transaction_id,
		"request_id": transaction.request_id,
		"local_profile_id": transaction.local_profile_id,
		"placement_id": transaction.placement_id,
		"reward_type": transaction.reward_type,
		"reward_amount": transaction.reward_amount,
		"source_run_id": transaction.source_run_id,
		"provider_id": transaction.provider_id,
		"provider_transaction_id": transaction.provider_transaction_id,
		"created_at_utc": transaction.created_at_utc,
		"utc_day": transaction.utc_day,
		"verification_status": transaction.verification_status,
		"state": "CREATED",
		"grant_status": "NOT_GRANTED",
	}
	_transactions[transaction.request_id] = row
	if _persist():
		return true
	_transactions.erase(transaction.request_id)
	return false


func find_by_request(request_id: String) -> Dictionary:
	return _transactions.get(request_id, {}).duplicate(true)


func update(request_id: String, changes: Dictionary) -> bool:
	if not _transactions.has(request_id):
		return false
	var row: Dictionary = _transactions[request_id]
	var previous: Dictionary = row.duplicate(true)
	for key: String in changes:
		if ALLOWED_FIELDS.has(key):
			row[key] = changes[key]
	if _persist():
		return true
	_transactions[request_id] = previous
	return false


func transactions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in _transactions.values():
		result.append(row.duplicate(true))
	return result


func export_data() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "transactions": transactions()}


func _persist() -> bool:
	if not _persist_callback.is_valid():
		return false
	return bool(_persist_callback.call(export_data()))


func _valid_row(row: Dictionary) -> bool:
	var raw_amount: Variant = row.get("reward_amount")
	var valid_amount: bool = (raw_amount is int or raw_amount is float) \
		and is_finite(float(raw_amount)) and float(raw_amount) >= 0.0 \
		and float(raw_amount) == floorf(float(raw_amount))
	return row.get("request_id") is String and not str(row["request_id"]).is_empty() \
		and row.get("reward_transaction_id") is String and row.get("local_profile_id") is String \
		and row.get("reward_type") is String and valid_amount \
		and row.get("state") is String \
		and row["state"] in ["CREATED", "SHOWING", "REWARD_PENDING", "VERIFIED", "GRANTED", "FAILED", "EXPIRED"]

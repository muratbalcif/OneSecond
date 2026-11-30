class_name CurrencyLedger
extends RefCounted

const SCHEMA_VERSION: int = 1
const MAX_AMOUNT: int = 1_000_000_000
const DAILY_REPEATABLE_LIMIT: int = 250
const TRANSACTION_TYPES: Array[String] = ["EARN", "SPEND", "REFUND", "ADJUSTMENT"]
const SYNC_STATES: Array[String] = ["LOCAL_ONLY", "SYNC_PENDING", "SERVER_CONFIRMED", "SYNC_CONFLICT"]

var _transactions: Array[Dictionary] = []
var _archived_transactions: Array[Dictionary] = []
var _transaction_digests: Dictionary[String, String] = {}
var _balance: int = 0
var _repeatable_by_day: Dictionary[String, int] = {}
var _refunds_by_original: Dictionary[String, int] = {}


func _init(payload: Dictionary = {}) -> void:
	_restore(payload)


func balance() -> int:
	return _balance


func repeatable_earned(utc_day: String) -> int:
	return int(_repeatable_by_day.get(utc_day, 0))


func apply(transaction: Dictionary) -> bool:
	var normalized: Dictionary = _validate(transaction)
	if normalized.is_empty():
		return false
	var id: String = normalized["transaction_id"]
	var digest: String = _digest(normalized)
	if _transaction_digests.has(id):
		return false
	var amount: int = normalized["amount"]
	var kind: String = normalized["transaction_type"]
	if kind == "SPEND" and amount > _balance:
		return false
	if kind == "REFUND" and not _valid_refund(normalized):
		return false
	if bool(normalized.get("repeatable", false)):
		if kind != "EARN":
			return false
		var day: String = normalized["utc_day"]
		var remaining: int = maxi(0, DAILY_REPEATABLE_LIMIT - repeatable_earned(day))
		amount = mini(amount, remaining)
		if amount == 0:
			return false
		normalized["amount"] = amount
	if kind == "SPEND":
		_balance -= amount
	else:
		_balance += amount
	if bool(normalized.get("repeatable", false)):
		var day: String = normalized["utc_day"]
		_repeatable_by_day[day] = repeatable_earned(day) + amount
	if kind == "REFUND":
		var original: String = normalized["original_transaction_id"]
		_refunds_by_original[original] = int(_refunds_by_original.get(original, 0)) + amount
	_transaction_digests[id] = digest
	_transactions.append(normalized)
	return true


func export_data() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"transactions": _transactions.duplicate(true),
		"archived_transactions": _archived_transactions.duplicate(true),
		"transaction_digests": _transaction_digests.duplicate(true),
	}


func transaction_history(limit: int = 100) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var start: int = maxi(0, _transactions.size() - clampi(limit, 0, 1000))
	for index: int in range(_transactions.size() - 1, start - 1, -1):
		result.append(_transactions[index].duplicate(true))
	return result


func compact(retain_recent: int = 512) -> void:
	# Keep every entry as an auditable archive and every digest for idempotency.
	# The runtime working set remains bounded to the most recent transactions.
	var keep_from: int = maxi(0, _transactions.size() - maxi(1, retain_recent))
	if keep_from <= 0:
		return
	var archive: Array = []
	for index: int in range(keep_from):
		archive.append(_transactions[index])
	_transactions = _transactions.slice(keep_from)
	# The archive is intentionally preserved in the exported ledger so history
	# and purchase/refund validation remain available after compaction.
	_archived_transactions.append_array(archive)


func _validate(transaction: Dictionary) -> Dictionary:
	var id: Variant = transaction.get("transaction_id")
	var kind: Variant = transaction.get("transaction_type")
	var amount_value: Variant = transaction.get("amount")
	var created: Variant = transaction.get("created_at")
	var id_pattern := RegEx.new()
	id_pattern.compile("^[A-Za-z0-9:_-]{3,180}$")
	if not id is String or id_pattern.search(id) == null:
		return {}
	if not kind is String or not TRANSACTION_TYPES.has(kind):
		return {}
	if not (amount_value is int or amount_value is float) or int(amount_value) <= 0 \
			or int(amount_value) > MAX_AMOUNT or floorf(float(amount_value)) != float(amount_value):
		return {}
	if not (created is int or created is float) or not is_finite(float(created)) \
			or created <= 0 or floorf(float(created)) != float(created):
		return {}
	if transaction.get("currency_code") != "SC" or transaction.get("schema_version") != SCHEMA_VERSION:
		return {}
	var source: Variant = transaction.get("source_type")
	var source_id: Variant = transaction.get("source_id")
	var sync: Variant = transaction.get("synchronization_status", "LOCAL_ONLY")
	if not source is String or source.is_empty() or source.length() > 48:
		return {}
	if not source_id is String or source_id.is_empty() or source_id.length() > 180:
		return {}
	if not sync is String or not SYNC_STATES.has(sync):
		return {}
	var result: Dictionary = transaction.duplicate(true)
	result["amount"] = int(amount_value)
	result["created_at"] = int(created)
	result["synchronization_status"] = sync
	if bool(result.get("repeatable", false)):
		if kind != "EARN" or not _valid_day(result.get("utc_day")):
			return {}
	if kind == "REFUND":
		var original: Variant = result.get("original_transaction_id")
		if not original is String or original.is_empty():
			return {}
	return result


func _valid_refund(transaction: Dictionary) -> bool:
	var original_id: String = transaction["original_transaction_id"]
	for original: Dictionary in _transactions:
		if original["transaction_id"] == original_id:
			if original["transaction_type"] != "SPEND":
				return false
			var spent: int = int(original["amount"])
			var refunded: int = int(_refunds_by_original.get(original_id, 0))
			return int(transaction["amount"]) <= spent - refunded
	return false


func _restore(payload: Dictionary) -> void:
	_transactions.clear()
	_transaction_digests.clear()
	_archived_transactions.clear()
	_balance = 0
	_repeatable_by_day.clear()
	_refunds_by_original.clear()
	if payload.get("schema_version", SCHEMA_VERSION) != SCHEMA_VERSION:
		return
	var archived: Variant = payload.get("archived_transactions", [])
	var recent: Variant = payload.get("transactions", [])
	var source: Array = []
	if archived is Array:
		source.append_array(archived)
	if recent is Array:
		source.append_array(recent)
	for item: Variant in source:
		if item is Dictionary:
			apply(item)
	var saved_digests: Variant = payload.get("transaction_digests", {})
	if saved_digests is Dictionary:
		for id: Variant in saved_digests:
			if id is String and saved_digests[id] is String and not _transaction_digests.has(id):
				_transaction_digests[id] = saved_digests[id]


func _digest(transaction: Dictionary) -> String:
	return JSON.stringify([
		transaction["transaction_id"], transaction["currency_code"], transaction["transaction_type"],
		transaction["amount"], transaction["source_type"], transaction["source_id"], transaction["created_at"],
		transaction["schema_version"], bool(transaction.get("repeatable", false)), transaction.get("utc_day", ""),
		transaction.get("original_transaction_id", ""),
	]).sha256_text()


func _valid_day(value: Variant) -> bool:
	if not value is String:
		return false
	var pattern := RegEx.new()
	pattern.compile("^\\d{4}-\\d{2}-\\d{2}$")
	return pattern.search(value) != null

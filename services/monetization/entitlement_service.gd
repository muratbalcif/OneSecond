class_name EntitlementService
extends RefCounted

var _entitlements: Dictionary[String, Array] = {}
var _seen_transactions: Dictionary[String, Dictionary] = {}
var _persist: Callable


func _init(payload: Dictionary = {}, persist: Callable = Callable()) -> void:
	_persist = persist
	var rows: Variant = payload.get("entitlements", [])
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary and row.get("id") is String and not str(row["id"]).is_empty():
				var id: String = str(row["id"])
				if not _entitlements.has(id):
					_entitlements[id] = []
				_entitlements[id].append(row.duplicate(true))
		var seen: Variant = payload.get("verified_transactions", [])
		if seen is Array:
			for transaction: Variant in seen:
				if transaction is Dictionary and transaction.get("transaction_id") is String \
						and not str(transaction["transaction_id"]).is_empty():
					_seen_transactions[str(transaction["transaction_id"])] = transaction.duplicate(true)


func has_entitlement(entitlement_id: String, profile_id: String) -> bool:
	if profile_id.is_empty() or not _entitlements.has(entitlement_id):
		return false
	for row: Variant in _entitlements[entitlement_id]:
		if row is Dictionary and row.get("local_profile_id") == profile_id:
			return true
	return false


func apply_verified(transaction: PurchaseTransaction, product: PurchaseProduct) -> bool:
	if transaction == null or product == null or transaction.verification_status != "VERIFIED" \
			or transaction.state != "VERIFIED" or transaction.transaction_id.is_empty() \
			or transaction.product_id != product.product_id or transaction.local_profile_id.is_empty():
		return false
	if _seen_transactions.has(transaction.transaction_id):
		var previous: Dictionary = _seen_transactions[transaction.transaction_id]
		return not bool(previous.get("revoked", false)) and previous.get("product_id") == product.product_id \
			and previous.get("local_profile_id") == transaction.local_profile_id
	var before: Dictionary = export_data()
	_seen_transactions[transaction.transaction_id] = {"transaction_id": transaction.transaction_id,
		"product_id": product.product_id, "local_profile_id": transaction.local_profile_id, "revoked": false}
	for id: String in product.entitlement_ids:
		if not _entitlements.has(id):
			_entitlements[id] = []
		_entitlements[id].append({"id": id, "product_id": product.product_id,
			"transaction_id": transaction.transaction_id, "local_profile_id": transaction.local_profile_id,
			"verified_at_utc": int(Time.get_unix_time_from_system())})
	if not _save():
		_restore(before)
		return false
	return true


func revoke_verified(transaction_id: String) -> bool:
	if transaction_id.is_empty() or not _seen_transactions.has(transaction_id) \
			or bool(_seen_transactions[transaction_id].get("revoked", false)):
		return false
	var before: Dictionary = export_data()
	_seen_transactions[transaction_id]["revoked"] = true
	for id: String in _entitlements.keys():
		var retained: Array[Dictionary] = []
		for row: Variant in _entitlements[id]:
			if row is Dictionary and row.get("transaction_id") != transaction_id:
				retained.append(row)
		if retained.is_empty():
			_entitlements.erase(id)
		else:
			_entitlements[id] = retained
	if not _save():
		_restore(before)
		return false
	return true


func apply_server_snapshot(payload: Dictionary, profile_id: String) -> bool:
	var raw_rows: Variant = payload.get("entitlements")
	if not raw_rows is Array or profile_id.is_empty():
		return false
	var before: Dictionary = export_data()
	var active_transaction_ids: Dictionary[String, bool] = {}
	var replacement_seen: Dictionary[String, Dictionary] = _seen_transactions.duplicate(true)
	var replacement: Dictionary[String, Array] = _entitlements.duplicate(true)
	for id: String in replacement.keys():
		var keep: Array = []
		for row: Variant in replacement[id]:
			if row is Dictionary and row.get("local_profile_id") != profile_id:
				keep.append(row)
		if keep.is_empty():
			replacement.erase(id)
		else:
			replacement[id] = keep
	for raw_row: Variant in raw_rows:
		if not raw_row is Dictionary:
			return false
		var id: Variant = raw_row.get("entitlementId")
		var product: Variant = raw_row.get("productId")
		var transaction_id: Variant = raw_row.get("transactionId")
		if not id is String or not product is String or not transaction_id is String \
				or id.is_empty() or product.is_empty() or transaction_id.is_empty():
			return false
		var entitlement_id: String = str(id)
		if not replacement.has(entitlement_id):
			replacement[entitlement_id] = []
		replacement[entitlement_id].append({"id": entitlement_id, "product_id": product,
			"transaction_id": transaction_id, "local_profile_id": profile_id,
			"verified_at_utc": int(Time.get_unix_time_from_system())})
		active_transaction_ids[str(transaction_id)] = true
		replacement_seen[str(transaction_id)] = {"transaction_id": str(transaction_id),
			"product_id": str(product), "local_profile_id": profile_id, "revoked": false}
	_entitlements = replacement
	_seen_transactions = replacement_seen
	for transaction_id: String in _seen_transactions:
		if _seen_transactions[transaction_id].get("local_profile_id") == profile_id \
				and not active_transaction_ids.has(transaction_id):
			_seen_transactions[transaction_id]["revoked"] = true
	if not _save():
		_restore(before)
		return false
	return true


func export_data() -> Dictionary:
	var rows: Array[Dictionary] = []
	for entries: Array in _entitlements.values():
		for row: Variant in entries:
			if row is Dictionary:
				rows.append(row.duplicate(true))
	var transactions: Array[Dictionary] = []
	for row: Dictionary in _seen_transactions.values():
		transactions.append(row.duplicate(true))
	return {"schema_version": 1, "entitlements": rows, "verified_transactions": transactions}


func _save() -> bool:
	return _persist.is_valid() and bool(_persist.call(export_data()))


func _restore(payload: Dictionary) -> void:
	_entitlements.clear()
	_seen_transactions.clear()
	var replacement := EntitlementService.new(payload)
	_entitlements = replacement._entitlements
	_seen_transactions = replacement._seen_transactions

extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var save_service: Node = root.get_node("SaveService")
	var cosmetic_service: Node = root.get_node("CosmeticService")
	var original: SaveStore = save_service.get("store")
	var path: String = str(OS.get_user_data_dir().path_join("os12-reward-economy.json"))
	DirAccess.remove_absolute(path)
	var store := SaveStore.new(path)
	_check(store.load_data() == OK, "fresh offline save store opens")
	save_service.set("store", store)
	cosmetic_service.set("economy", {"schema_version": 1, "ledger": {"schema_version": 1, "transactions": [], "archived_transactions": [], "transaction_digests": {}}, "purchase_receipts": {}})
	_check(cosmetic_service.has_method("grant_monetization_reward"), "cosmetic economy exposes the shared wallet grant boundary")
	if cosmetic_service.has_method("grant_monetization_reward"):
		var transaction := {"reward_transaction_id": "reward:os12_request_1", "request_id": "os12_request_1",
			"local_profile_id": "local-profile", "reward_type": "shop_bonus", "reward_amount": 25,
			"source_run_id": "", "utc_day": "2026-11-30", "verification_status": "LOCAL_ONLY",
			"state": "REWARD_PENDING"}
		_check(bool(cosmetic_service.call("grant_monetization_reward", transaction)), "reward callback grants through OS-11 currency ledger")
		_check(int(cosmetic_service.call("wallet_balance")) == 25, "rewarded SC share the existing wallet balance")
		_check(bool(cosmetic_service.call("grant_monetization_reward", transaction)), "recovered duplicate resolves as already granted")
		_check(int(cosmetic_service.call("wallet_balance")) == 25, "duplicate reward does not change balance")
		var conflicting: Dictionary = transaction.duplicate(true)
		conflicting["reward_amount"] = 50
		_check(not bool(cosmetic_service.call("grant_monetization_reward", conflicting)), "conflicting duplicate reward is rejected")
		var reopened := SaveStore.new(path)
		_check(reopened.load_data() == OK, "reward save reloads")
		var saved_economy: Dictionary = reopened.economy_payload()
		var ledger := CurrencyLedger.new(saved_economy.get("ledger", {}))
		_check(ledger.balance() == 25, "reward survives app restart exactly once")
	save_service.set("store", original)
	DirAccess.remove_absolute(path)
	print("OS-12 reward economy: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

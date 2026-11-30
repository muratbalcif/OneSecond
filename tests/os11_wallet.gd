extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ledger_script: Script = load("res://core/economy/currency_ledger.gd")
	var wallet: Object = ledger_script.new() if ledger_script != null else null
	_check(wallet != null, "ledger implementation is available")
	if wallet == null:
		print("OS-11 wallet: %d checks, %d failures" % [_checks, _failures])
		quit(1)
		return
	var starter := _transaction("starter:local-profile", "EARN", 200, "initial_profile", "local-profile")
	_check(wallet.apply(starter), "first profile grant is recorded")
	_check(wallet.balance() == 200, "starter balance is 200 SC")
	_check(not wallet.apply(starter), "starter grant is exactly once")
	_check(wallet.balance() == 200, "duplicate starter grant does not change balance")
	var first_round := _transaction("ranked:run-1:round-1", "EARN", 1, "competitive_round", "run-1:1")
	first_round["repeatable"] = true
	first_round["utc_day"] = "2026-11-30"
	_check(wallet.apply(first_round), "eligible repeatable reward is accepted")
	var bulk := _transaction("ranked:run-2:rounds", "EARN", 249, "competitive_run", "run-2")
	bulk["repeatable"] = true
	bulk["utc_day"] = "2026-11-30"
	_check(wallet.apply(bulk), "remaining daily earning allowance is accepted")
	var over_limit := _transaction("ranked:run-3:round-1", "EARN", 1, "competitive_round", "run-3:1")
	over_limit["repeatable"] = true
	over_limit["utc_day"] = "2026-11-30"
	_check(not wallet.apply(over_limit), "daily repeatable earnings stop at 250 SC")
	_check(wallet.repeatable_earned("2026-11-30") == 250, "daily repeatable earning total is exact")
	var spend := _transaction("purchase:item-1", "SPEND", 150, "purchase", "item-1")
	_check(wallet.apply(spend), "purchase spend is accepted")
	_check(wallet.balance() == 300, "spend updates derived wallet balance")
	_check(not wallet.apply(spend), "purchase spend cannot be repeated")
	_check(not wallet.apply(_transaction("purchase:item-2", "SPEND", 301, "purchase", "item-2")), "insufficient balance cannot be spent")
	_check(wallet.balance() == 300, "rejected spend leaves balance unchanged")
	var restored: Object = ledger_script.new(wallet.export_data())
	_check(restored.balance() == wallet.balance(), "wallet balance survives serialization")
	_check(not restored.apply(spend), "deduplication survives serialization")
	print("OS-11 wallet: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _transaction(id: String, kind: String, amount: int, source: String, source_id: String) -> Dictionary:
	return {"transaction_id": id, "currency_code": "SC", "transaction_type": kind, "amount": amount,
		"source_type": source, "source_id": source_id, "created_at": 1796040000,
		"schema_version": 1, "synchronization_status": "LOCAL_ONLY"}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

extends SceneTree

var _checks: int
var _failures: int
var _grants: Dictionary[String, int] = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var service_script: Script = load("res://services/monetization/rewarded_ad_service.gd")
	var store_script: Script = load("res://services/monetization/reward_transaction_store.gd")
	_check(service_script != null, "rewarded ad service is available")
	_check(store_script != null, "persistent reward transaction store is available")
	if service_script == null or store_script == null:
		print("OS-12 reward transactions: %d checks, %d failures" % [_checks, _failures])
		quit(1)
		return
	var provider: Object = load("res://services/monetization/mock_ad_provider.gd").new()
	provider.initialize(null)
	provider.load_rewarded("rewarded_shop_bonus")
	var config: Resource = load("res://data/monetization/ad_config.tres")
	var rewards: Resource = load("res://data/monetization/reward_config.tres")
	var policy: Object = load("res://services/monetization/ad_frequency_policy.gd").new(config)
	var persisted: Array[Dictionary] = []
	var store: Object = store_script.new({}, Callable(self, "_save_transactions").bind(persisted))
	var service: Object = service_script.new(provider, policy, store, Callable(self, "_grant_reward"), rewards)
	service.set_current_profile("profile-a")
	var context: AdRequestContext = AdRequestContext.new()
	context.placement_id = "rewarded_shop_bonus"
	context.local_profile_id = "profile-a"
	context.source_run_id = "run-a"
	var request_id: String = service.request_reward(context, "shop_bonus", 25, "2026-11-30", 1000)
	_check(not request_id.is_empty(), "eligible reward creates a unique request")
	_check(store.find_by_request(request_id).get("state") == "SHOWING", "reward transaction persists before display")
	var result := AdResult.new()
	_check(provider.finish_rewarded(request_id, "rewarded_shop_bonus", true, "shop_bonus", 25), "mock provider emits earned reward")
	_check(_grants.get(request_id) == 25, "verified callback grants exact amount once")
	_check(store.find_by_request(request_id).get("state") == "GRANTED", "reward transaction records granted state")
	result.request_id = request_id
	result.placement_id = "rewarded_shop_bonus"
	result.event_type = &"AD_REWARD_EARNED"
	result.reward_type = "shop_bonus"
	result.reward_amount = 25
	_check(not service.handle_callback(result), "duplicate callback is ignored")
	_check(_grants.size() == 1, "duplicate callback cannot grant twice")
	var stale := result.duplicate() as AdResult
	stale.request_id = "stale-request"
	_check(not service.handle_callback(stale), "stale request callback is ignored")
	_check(persisted.size() >= 3, "transaction states are persisted through callback")
	var serialized: String = JSON.stringify(store.export_data())
	var parsed := JSON.new()
	_check(parsed.parse(serialized) == OK and parsed.data is Dictionary, "reward transaction payload serializes as JSON")
	if parsed.data is Dictionary:
		var restored: Object = store_script.new(parsed.data)
		_check(restored.find_by_request(request_id).get("state") == "GRANTED", "JSON-decoded transactions restore despite integral float fields")
	service.dispose()
	provider.dispose()
	print("OS-12 reward transactions: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _save_transactions(payload: Dictionary, snapshots: Array[Dictionary]) -> bool:
	snapshots.append(payload.duplicate(true))
	return true


func _grant_reward(transaction: Dictionary) -> bool:
	var request_id: String = str(transaction.get("request_id", ""))
	if _grants.has(request_id):
		return false
	_grants[request_id] = int(transaction.get("reward_amount", 0))
	return true


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

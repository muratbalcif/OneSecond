class_name RewardedAdService
extends RefCounted

const DAILY_BONUS: String = "daily_bonus"
const DOUBLE_COINS: String = "double_coins"
const SHOP_BONUS: String = "shop_bonus"
const COSMETIC_TRIAL: String = "cosmetic_trial"

var _provider: AdProvider
var _frequency: AdFrequencyPolicy
var _store: RewardTransactionStore
var _grant_handler: Callable
var _config: Resource
var _persist_frequency: Callable
var _current_profile_id: String = ""
var _next_rewarded_after_msec: int = -1


func _init(provider: AdProvider, frequency: AdFrequencyPolicy, store: RewardTransactionStore,
		grant_handler: Callable, reward_config: Resource, persist_frequency: Callable = Callable()) -> void:
	_provider = provider
	_frequency = frequency
	_store = store
	_grant_handler = grant_handler
	_config = reward_config
	_persist_frequency = persist_frequency
	if _provider != null and not _provider.ad_event.is_connected(_on_provider_event):
		_provider.ad_event.connect(_on_provider_event)


func set_current_profile(profile_id: String) -> void:
	_current_profile_id = profile_id


func request_reward(context: AdRequestContext, reward_type: String, amount: int, utc_day: String, monotonic_msec: int) -> String:
	if context == null or _provider == null or _store == null or _frequency == null or _grant_handler.is_null():
		return ""
	if context.local_profile_id.is_empty() or context.local_profile_id != _current_profile_id:
		return ""
	if not _valid_reward_request(reward_type, amount, context.source_run_id, utc_day):
		return ""
	if monotonic_msec < _next_rewarded_after_msec or not _frequency.can_show_rewarded(utc_day, monotonic_msec):
		return ""
	if not _provider.is_rewarded_ready(context.placement_id):
		return ""
	if context.request_id.is_empty():
		context.request_id = AdRequestContext.create(context.placement_id, context.local_profile_id, context.source_run_id, context.game_mode).request_id
	var transaction := RewardTransaction.new()
	transaction.reward_transaction_id = "reward:%s" % context.request_id
	transaction.request_id = context.request_id
	transaction.local_profile_id = context.local_profile_id
	transaction.placement_id = context.placement_id
	transaction.reward_type = reward_type
	transaction.reward_amount = amount
	transaction.source_run_id = context.source_run_id
	transaction.provider_id = "admob"
	transaction.created_at_utc = int(Time.get_unix_time_from_system())
	transaction.utc_day = utc_day
	transaction.state = RewardTransaction.State.CREATED
	if not _store.create(transaction):
		return ""
	if not _store.update(transaction.request_id, {"state": "SHOWING"}):
		return ""
	_frequency.record_rewarded_shown(utc_day, monotonic_msec)
	if _persist_frequency.is_valid() and not bool(_persist_frequency.call(_frequency.export_data())):
		_store.update(transaction.request_id, {"state": "FAILED", "grant_status": "NOT_GRANTED"})
		return ""
	_next_rewarded_after_msec = monotonic_msec + int(_config.get("rewarded_cooldown_seconds")) * 1000
	_provider.show_rewarded(context.placement_id, context.request_id)
	return context.request_id


func handle_callback(result: AdResult) -> bool:
	if result == null or result.event_type != &"AD_REWARD_EARNED" or not result.is_reward_earned():
		return false
	var transaction: Dictionary = _store.find_by_request(result.request_id)
	if transaction.is_empty() or transaction.get("state") not in ["SHOWING", "REWARD_PENDING"]:
		return false
	if transaction.get("local_profile_id") != _current_profile_id or transaction.get("placement_id") != result.placement_id:
		return false
	if transaction.get("reward_type") != result.reward_type or int(transaction.get("reward_amount", -1)) != result.reward_amount:
		return false
	if not _store.update(result.request_id, {"state": "REWARD_PENDING", "provider_transaction_id": result.provider_transaction_id,
			"verification_status": "LOCAL_ONLY"}):
		return false
	transaction = _store.find_by_request(result.request_id)
	if not bool(_grant_handler.call(transaction.duplicate(true))):
		return false
	return _store.update(result.request_id, {"state": "GRANTED", "grant_status": "GRANTED", "verification_status": "LOCAL_ONLY"})


func recover_pending() -> int:
	var expired: int
	for transaction: Dictionary in _store.transactions():
		if transaction.get("state") in ["CREATED", "SHOWING"]:
			if _store.update(str(transaction["request_id"]), {"state": "EXPIRED", "grant_status": "NOT_GRANTED"}):
				expired += 1
	return expired


func dispose() -> void:
	if _provider != null and _provider.ad_event.is_connected(_on_provider_event):
		_provider.ad_event.disconnect(_on_provider_event)
	_provider = null
	_store = null
	_frequency = null
	_grant_handler = Callable()
	_persist_frequency = Callable()


func _on_provider_event(result: AdResult) -> void:
	if result.event_type == &"AD_REWARD_EARNED":
		handle_callback(result)
	elif result.event_type in [&"AD_DISMISSED", &"AD_SHOW_FAILED"]:
		var transaction: Dictionary = _store.find_by_request(result.request_id)
		if not transaction.is_empty() and transaction.get("state") == "SHOWING":
			_store.update(result.request_id, {"state": "FAILED", "grant_status": "NOT_GRANTED"})


func _valid_reward_request(reward_type: String, amount: int, source_run_id: String, utc_day: String) -> bool:
	if not utc_day.is_valid_filename() or utc_day.length() != 10:
		return false
	var all: Array[Dictionary] = _store.transactions()
	match reward_type:
		DAILY_BONUS:
			if amount != int(_config.get("daily_bonus_sc")):
				return false
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == DAILY_BONUS and transaction.get("utc_day") == utc_day \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					return false
		SHOP_BONUS:
			if amount != int(_config.get("shop_bonus_sc")):
				return false
			var daily_count: int
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == SHOP_BONUS and transaction.get("utc_day") == utc_day \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					daily_count += 1
			return daily_count < int(_config.get("shop_bonus_daily_limit"))
		DOUBLE_COINS:
			if amount <= 0 or amount > int(_config.get("double_coins_max_sc")) or source_run_id.is_empty():
				return false
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == DOUBLE_COINS and transaction.get("source_run_id") == source_run_id \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					return false
			return true
		COSMETIC_TRIAL:
			if amount != 0 or int(_config.get("cosmetic_trial_seconds")) <= 0:
				return false
			var daily_count: int
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == COSMETIC_TRIAL and transaction.get("utc_day") == utc_day \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					daily_count += 1
			return daily_count < int(_config.get("cosmetic_trial_daily_limit"))
	return false

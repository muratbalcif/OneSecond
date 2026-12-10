class_name RewardedAdService
extends RefCounted

const DAILY_BONUS: String = "daily_bonus"
const DOUBLE_COINS: String = "double_coins"
const SHOP_BONUS: String = "shop_bonus"
const COSMETIC_TRIAL: String = "cosmetic_trial"
const GAME_OVER_CONTINUE: String = "game_over_continue"
const GAME_OVER_DOUBLE_SCORE: String = "game_over_double_score"
const CURRENCY_TYPES: Array[String] = [DAILY_BONUS, SHOP_BONUS]
## AdMob may report the reward just after the dismiss callback on some devices; wait before calling it a skip.
const LATE_REWARD_GRACE_SEC: float = 0.75

var _provider: AdProvider
var _frequency: AdFrequencyPolicy
var _store: RewardTransactionStore
var _grant_handler: Callable
var _config: Resource
var _persist_frequency: Callable
var _coordinator: FullscreenCoordinator
var _request_guard: Callable
var _active_request_id: String = ""
var _current_profile_id: String = ""
var _next_rewarded_after_msec: int = -1


func _init(provider: AdProvider, frequency: AdFrequencyPolicy, store: RewardTransactionStore,
		grant_handler: Callable, reward_config: Resource, persist_frequency: Callable = Callable(),
		coordinator: FullscreenCoordinator = null, request_guard: Callable = Callable()) -> void:
	_provider = provider
	_frequency = frequency
	_store = store
	_grant_handler = grant_handler
	_config = reward_config
	_persist_frequency = persist_frequency
	_coordinator = coordinator
	_request_guard = request_guard
	if _provider != null and not _provider.ad_event.is_connected(_on_provider_event):
		_provider.ad_event.connect(_on_provider_event)


func set_current_profile(profile_id: String) -> void:
	_current_profile_id = profile_id


func request_reward(context: AdRequestContext, reward_type: String, amount: int, utc_day: String, monotonic_msec: int) -> String:
	if context == null or _provider == null or _store == null or _frequency == null or _grant_handler.is_null() \
			or _coordinator == null or not _request_guard.is_valid() or not bool(_request_guard.call(context)):
		return ""
	if context.local_profile_id.is_empty() or context.local_profile_id != _current_profile_id:
		return ""
	if not _valid_reward_request(reward_type, amount, context.source_run_id, utc_day):
		return ""
	# The cooldown paces currency rewards; game-over continue / double score grant no currency, so only the daily cap applies.
	if reward_type in [GAME_OVER_CONTINUE, GAME_OVER_DOUBLE_SCORE]:
		if _frequency.daily_rewarded_remaining(utc_day) <= 0:
			return ""
	elif monotonic_msec < _next_rewarded_after_msec or not _frequency.can_show_rewarded(utc_day, monotonic_msec):
		return ""
	if not _provider.is_rewarded_ready(context.placement_id):
		return ""
	if context.request_id.is_empty():
		context.request_id = AdRequestContext.create(context.placement_id, context.local_profile_id, context.source_run_id, context.game_mode).request_id
	if not _coordinator.begin("rewarded", context.request_id, context.foreground, true,
		context.round_active, context.purchase_active):
		return ""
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
		_coordinator.finish(context.request_id)
		return ""
	if not _store.update(transaction.request_id, {"state": "SHOWING"}):
		_coordinator.finish(context.request_id)
		return ""
	_frequency.record_rewarded_shown(utc_day, monotonic_msec)
	if _persist_frequency.is_valid() and not bool(_persist_frequency.call(_frequency.export_data())):
		_store.update(transaction.request_id, {"state": "FAILED", "grant_status": "NOT_GRANTED"})
		_coordinator.finish(context.request_id)
		return ""
	_next_rewarded_after_msec = monotonic_msec + int(_config.get("rewarded_cooldown_seconds")) * 1000
	_active_request_id = context.request_id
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
	# The handler returns false for online currency rewards: those stay REWARD_PENDING until the server's SSV grant.
	if not bool(_grant_handler.call(transaction.duplicate(true))):
		return false
	return _store.update(result.request_id, {"state": "GRANTED", "grant_status": "GRANTED", "verification_status": "LOCAL_ONLY"})


## Online currency rewards: the native reward was earned, the server grant (AdMob SSV) is awaited.
func mark_ssv_pending(request_id: String) -> bool:
	var row: Dictionary = _store.find_by_request(request_id) if _store != null else {}
	return not row.is_empty() and row.get("state") == "REWARD_PENDING" \
		and _store.update(request_id, {"verification_status": "SSV_PENDING"})


## Settles an SSV-pending reward with the server's answer (GRANTED, or refused by a server limit).
func complete_server_grant(request_id: String, granted: bool) -> bool:
	var row: Dictionary = _store.find_by_request(request_id) if _store != null else {}
	if row.is_empty() or row.get("verification_status") != "SSV_PENDING":
		return false
	if granted:
		return _store.update(request_id, {"state": "GRANTED", "grant_status": "GRANTED", "verification_status": "SERVER_VERIFIED"})
	return _store.update(request_id, {"state": "FAILED", "grant_status": "NOT_GRANTED", "verification_status": "SERVER_REFUSED"})


func ssv_pending() -> Array[Dictionary]:
	if _store == null:
		return []
	return _store.transactions().filter(func(row: Dictionary) -> bool:
		return row.get("verification_status") == "SSV_PENDING" and row.get("state") == "REWARD_PENDING")


func currency_rewards_today(utc_day: String) -> int:
	if _store == null:
		return 0
	return _store.transactions().filter(func(row: Dictionary) -> bool:
		return row.get("reward_type") in CURRENCY_TYPES and row.get("utc_day") == utc_day \
			and row.get("state") not in ["FAILED", "EXPIRED"]).size()


func reward_count_today(reward_type: String, utc_day: String) -> int:
	if _store == null:
		return 0
	return _store.transactions().filter(func(transaction: Dictionary) -> bool:
		return transaction.get("reward_type") == reward_type and transaction.get("utc_day") == utc_day \
			and transaction.get("state") not in ["FAILED", "EXPIRED"]).size()


func transaction(request_id: String) -> Dictionary:
	return _store.find_by_request(request_id) if _store != null else {}


func recover_pending() -> int:
	var expired: int
	for transaction: Dictionary in _store.transactions():
		if transaction.get("state") in ["CREATED", "SHOWING"]:
			if _store.update(str(transaction["request_id"]), {"state": "EXPIRED", "grant_status": "NOT_GRANTED"}):
				expired += 1
	return expired


func cancel_active() -> void:
	if _active_request_id.is_empty():
		return
	var canceled_id: String = _active_request_id
	_store.update(canceled_id, {"state": "FAILED", "grant_status": "NOT_GRANTED"})
	_coordinator.finish(canceled_id)
	_active_request_id = ""


func dispose() -> void:
	if _provider != null and _provider.ad_event.is_connected(_on_provider_event):
		_provider.ad_event.disconnect(_on_provider_event)
	_provider = null
	_store = null
	_frequency = null
	_grant_handler = Callable()
	_persist_frequency = Callable()
	_request_guard = Callable()
	_coordinator = null
	_active_request_id = ""


func _on_provider_event(result: AdResult) -> void:
	if result == null or result.request_id != _active_request_id:
		return
	if result.event_type == &"AD_REWARD_EARNED":
		handle_callback(result)
	elif result.event_type == &"AD_DISMISSED":
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and LATE_REWARD_GRACE_SEC > 0.0:
			var request_id: String = result.request_id
			tree.create_timer(LATE_REWARD_GRACE_SEC).timeout.connect(func() -> void: _close_request(request_id))
			return
		_close_request(result.request_id)
		return
	elif result.event_type == &"AD_SHOW_FAILED":
		_close_request(result.request_id)
		return
	if result.event_type == &"AD_REWARD_EARNED":
		_coordinator.finish(_active_request_id)
		_active_request_id = ""


func _close_request(request_id: String) -> void:
	if _store == null or request_id != _active_request_id:
		return
	var transaction: Dictionary = _store.find_by_request(request_id)
	if not transaction.is_empty() and transaction.get("state") == "SHOWING":
		_store.update(request_id, {"state": "FAILED", "grant_status": "NOT_GRANTED"})
	_coordinator.finish(request_id)
	_active_request_id = ""


func _valid_reward_request(reward_type: String, amount: int, source_run_id: String, utc_day: String) -> bool:
	if not utc_day.is_valid_filename() or utc_day.length() != 10:
		return false
	var all: Array[Dictionary] = _store.transactions()
	match reward_type:
		DAILY_BONUS:
			if amount != int(_config.get("daily_bonus_sc")) or currency_rewards_today(utc_day) >= _currency_limit():
				return false
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == DAILY_BONUS and transaction.get("utc_day") == utc_day \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					return false
			return true
		SHOP_BONUS:
			if amount != int(_config.get("shop_bonus_sc")) or currency_rewards_today(utc_day) >= _currency_limit():
				return false
			var daily_count: int
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == SHOP_BONUS and transaction.get("utc_day") == utc_day \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					daily_count += 1
			return daily_count < int(_config.get("shop_bonus_daily_limit"))
		DOUBLE_COINS:
			return false # Requires persisted eligible-run reward evidence before this reward can be offered.
		GAME_OVER_CONTINUE:
			if amount != 1 or source_run_id.is_empty():
				return false
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == GAME_OVER_CONTINUE \
						and transaction.get("source_run_id") == source_run_id \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					return false
			return true
		GAME_OVER_DOUBLE_SCORE:
			if amount != 1 or source_run_id.is_empty():
				return false
			for transaction: Dictionary in all:
				if transaction.get("reward_type") == GAME_OVER_DOUBLE_SCORE \
						and transaction.get("source_run_id") == source_run_id \
						and transaction.get("state") not in ["FAILED", "EXPIRED"]:
					return false
			return true
		COSMETIC_TRIAL:
			return false # Timed entitlements are reserved until expiry-aware ownership is implemented.
	return false


func _currency_limit() -> int:
	var limit: Variant = _config.get("currency_reward_daily_limit")
	return int(limit) if limit != null else 5

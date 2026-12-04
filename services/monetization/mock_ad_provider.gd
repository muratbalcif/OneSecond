class_name MockAdProvider
extends AdProvider

var _ready_rewarded: Dictionary[String, bool] = {}
var _ready_interstitial: Dictionary[String, bool] = {}
var _active_request_id: String = ""
var _active_format: AdFormat.Value = AdFormat.Value.REWARDED


func initialize(_config: Resource) -> void:
	_initialized = true
	initialization_completed.emit()


func load_rewarded(placement_id: String) -> void:
	_ready_rewarded[placement_id] = true
	_emit(placement_id, AdFormat.Value.REWARDED, AdState.Value.READY)


func is_rewarded_ready(placement_id: String) -> bool:
	return bool(_ready_rewarded.get(placement_id, false))


func show_rewarded(placement_id: String, request_id: String) -> void:
	if not is_rewarded_ready(placement_id) or not _begin_show(request_id, AdFormat.Value.REWARDED):
		_emit(placement_id, AdFormat.Value.REWARDED, AdState.Value.FAILED, request_id, "NOT_READY_OR_BUSY")
		return
	_ready_rewarded[placement_id] = false
	_emit(placement_id, AdFormat.Value.REWARDED, AdState.Value.SHOWING, request_id)


func load_interstitial(placement_id: String) -> void:
	_ready_interstitial[placement_id] = true
	_emit(placement_id, AdFormat.Value.INTERSTITIAL, AdState.Value.READY)


func is_interstitial_ready(placement_id: String) -> bool:
	return bool(_ready_interstitial.get(placement_id, false))


func show_interstitial(placement_id: String, request_id: String) -> void:
	if not is_interstitial_ready(placement_id) or not _begin_show(request_id, AdFormat.Value.INTERSTITIAL):
		_emit(placement_id, AdFormat.Value.INTERSTITIAL, AdState.Value.FAILED, request_id, "NOT_READY_OR_BUSY")
		return
	_ready_interstitial[placement_id] = false
	_emit(placement_id, AdFormat.Value.INTERSTITIAL, AdState.Value.SHOWING, request_id)


func load_banner(placement_id: String) -> void:
	_emit(placement_id, AdFormat.Value.BANNER, AdState.Value.READY)


func show_banner(placement_id: String) -> void:
	_emit(placement_id, AdFormat.Value.BANNER, AdState.Value.SHOWING)


func hide_banner() -> void:
	pass


func destroy_banner() -> void:
	pass


func emit_banner_failure(placement_id: String = "banner_menu") -> void:
	_emit(placement_id, AdFormat.Value.BANNER, AdState.Value.FAILED)


func set_privacy_configuration(_configuration: Dictionary) -> void:
	pass


func finish_rewarded(request_id: String, placement_id: String, earned: bool, reward_type: String = "", reward_amount: int = 0) -> bool:
	if request_id.is_empty() or request_id != _active_request_id or _active_format != AdFormat.Value.REWARDED:
		return false
	var result := AdResult.new()
	result.request_id = request_id
	result.placement_id = placement_id
	result.format = AdFormat.Value.REWARDED
	result.state = AdState.Value.READY if earned else AdState.Value.IDLE
	result.event_type = &"AD_REWARD_EARNED" if earned else &"AD_DISMISSED"
	result.reward_type = reward_type if earned else ""
	result.reward_amount = reward_amount if earned else 0
	_active_request_id = ""
	ad_event.emit(result)
	return true


func finish_interstitial(request_id: String, placement_id: String) -> bool:
	if request_id.is_empty() or request_id != _active_request_id or _active_format != AdFormat.Value.INTERSTITIAL:
		return false
	_emit(placement_id, AdFormat.Value.INTERSTITIAL, AdState.Value.IDLE, request_id)
	_active_request_id = ""
	return true


func dispose() -> void:
	_active_request_id = ""
	_ready_rewarded.clear()
	_ready_interstitial.clear()
	_initialized = false


func _begin_show(request_id: String, format: AdFormat.Value) -> bool:
	if not _initialized or request_id.is_empty() or not _active_request_id.is_empty():
		return false
	_active_request_id = request_id
	_active_format = format
	return true


func _emit(placement_id: String, format: AdFormat.Value, state: AdState.Value, request_id: String = "", error_code: String = "") -> void:
	var result := AdResult.new()
	result.request_id = request_id
	result.placement_id = placement_id
	result.format = format
	result.state = state
	result.error_code = error_code
	match state:
		AdState.Value.READY:
			result.event_type = &"AD_LOADED"
		AdState.Value.SHOWING:
			result.event_type = &"AD_SHOW_STARTED"
		AdState.Value.FAILED:
			result.event_type = &"AD_LOAD_FAILED" if format == AdFormat.Value.BANNER and request_id.is_empty() else &"AD_SHOW_FAILED"
		AdState.Value.IDLE:
			result.event_type = &"AD_DISMISSED"
		_:
			result.event_type = &""
	ad_event.emit(result)

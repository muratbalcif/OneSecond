class_name DisabledAdProvider
extends AdProvider


func initialize(_config: Resource) -> void:
	_initialized = false
	initialization_failed.emit("PROVIDER_DISABLED")


func load_rewarded(placement_id: String) -> void:
	_emit_failure(placement_id, AdFormat.Value.REWARDED)


func is_rewarded_ready(_placement_id: String) -> bool:
	return false


func show_rewarded(placement_id: String, request_id: String) -> void:
	_emit_failure(placement_id, AdFormat.Value.REWARDED, request_id)


func load_interstitial(placement_id: String) -> void:
	_emit_failure(placement_id, AdFormat.Value.INTERSTITIAL)


func is_interstitial_ready(_placement_id: String) -> bool:
	return false


func show_interstitial(placement_id: String, request_id: String) -> void:
	_emit_failure(placement_id, AdFormat.Value.INTERSTITIAL, request_id)


func load_banner(placement_id: String) -> void:
	_emit_failure(placement_id, AdFormat.Value.BANNER)


func show_banner(placement_id: String) -> void:
	_emit_failure(placement_id, AdFormat.Value.BANNER)


func hide_banner() -> void:
	pass


func destroy_banner() -> void:
	pass


func set_privacy_configuration(_configuration: Dictionary) -> void:
	pass


func _emit_failure(placement_id: String, format: AdFormat.Value, request_id: String = "") -> void:
	var result := AdResult.new()
	result.request_id = request_id
	result.placement_id = placement_id
	result.format = format
	result.state = AdState.Value.DISABLED
	result.event_type = &"AD_SHOW_FAILED"
	result.error_code = "PROVIDER_DISABLED"
	ad_event.emit(result)

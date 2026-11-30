class_name AdService
extends RefCounted

signal presentation_finished(request_id: String, event_type: StringName)

var coordinator: FullscreenCoordinator
var _provider: AdProvider
var _frequency: AdFrequencyPolicy
var _config: AdConfig
var _persist_frequency: Callable
var _active_request_id: String = ""


func _init(provider: AdProvider, frequency: AdFrequencyPolicy, config: AdConfig,
		fullscreen: FullscreenCoordinator, persist_frequency: Callable = Callable()) -> void:
	_provider = provider
	_frequency = frequency
	_config = config
	coordinator = fullscreen
	_persist_frequency = persist_frequency
	if _provider != null:
		_provider.ad_event.connect(_on_provider_event)


func request_interstitial(context: AdRequestContext, utc_day: String, monotonic_msec: int) -> String:
	if context == null or _provider == null or _frequency == null or _config == null \
			or not _config.ads_enabled or not _config.interstitial_enabled \
			or not context.consent_permits_ads or not context.ad_ready \
			or not _provider.is_interstitial_ready(context.placement_id):
		return ""
	if not _frequency.can_show_interstitial(context, utc_day, monotonic_msec):
		return ""
	if context.request_id.is_empty():
		context.request_id = AdRequestContext.create(context.placement_id, context.local_profile_id,
			context.source_run_id, context.game_mode).request_id
	if not coordinator.begin("interstitial", context.request_id, context.foreground,
		context.result_presented, context.round_active, context.purchase_active):
		return ""
	_frequency.record_interstitial_shown(utc_day, monotonic_msec)
	if _persist_frequency.is_valid() and not bool(_persist_frequency.call(_frequency.export_data())):
		coordinator.finish(context.request_id)
		return ""
	_active_request_id = context.request_id
	_provider.show_interstitial(context.placement_id, context.request_id)
	return context.request_id


func cancel() -> void:
	if coordinator != null and coordinator.is_active() and coordinator.active_request_id == _active_request_id:
		coordinator.cancel_active()
	_active_request_id = ""


func dispose() -> void:
	if _provider != null and _provider.ad_event.is_connected(_on_provider_event):
		_provider.ad_event.disconnect(_on_provider_event)
	cancel()
	_provider = null
	_frequency = null
	_config = null
	coordinator = null
	_persist_frequency = Callable()


func _on_provider_event(result: AdResult) -> void:
	if result == null or result.request_id != _active_request_id:
		return
	if result.event_type in [&"AD_DISMISSED", &"AD_SHOW_FAILED", &"AD_CLOSED"] or result.state in [AdState.Value.FAILED, AdState.Value.IDLE]:
		var finished_id: String = _active_request_id
		coordinator.finish(finished_id)
		_active_request_id = ""
		presentation_finished.emit(finished_id, result.event_type)

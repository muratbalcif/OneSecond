class_name InterstitialController
extends AdService

## Named interstitial façade over AdService: preload, show once, continue on dismiss/failure.


func ensure_loaded(placement_id: String = "interstitial_natural_game_over") -> void:
	if _provider == null or _config == null or not _config.ads_enabled or not _config.interstitial_enabled:
		return
	if _provider.is_interstitial_ready(placement_id):
		return
	_provider.load_interstitial(placement_id)


func try_show(context: AdRequestContext, utc_day: String, monotonic_msec: int) -> String:
	return request_interstitial(context, utc_day, monotonic_msec)

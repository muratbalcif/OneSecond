class_name AdAnalytics
extends RefCounted

## Ad funnel analytics: requests, loads, impressions, failures, completions and rewards per format/placement.
## Every event is logged as `[ADS] <event> format=… placement=… detail=…` (logcat) and counted for the session;
## `event_logged` is the hook for a remote sink (Firebase Analytics is not bundled yet).

signal event_logged(event: String, params: Dictionary)

const EVENTS: Array[String] = [
	"request", "blocked", "load", "load_failed", "impression", "show_failed", "completed",
	"reward_earned", "reward_granted", "reward_pending", "reward_refused",
]

var _counts: Dictionary = {} # "format:event" -> int


func record(event: String, format: String, placement: String = "", detail: String = "") -> void:
	if not event in EVENTS:
		return
	var key: String = "%s:%s" % [format, event]
	_counts[key] = int(_counts.get(key, 0)) + 1
	var params: Dictionary = {"format": format, "placement": placement, "detail": detail}
	print("[ADS] %s format=%s placement=%s detail=%s" % [event, format, placement, detail])
	event_logged.emit(event, params)


func count(format: String, event: String) -> int:
	return int(_counts.get("%s:%s" % [format, event], 0))


func snapshot() -> Dictionary:
	return _counts.duplicate()


## Maps a provider AdResult to the funnel; connect to AdProvider.ad_event.
func on_ad_event(result: AdResult) -> void:
	if result == null:
		return
	var format: String = "rewarded" if result.format == AdFormat.Value.REWARDED \
		else "banner" if result.format == AdFormat.Value.BANNER else "interstitial"
	match result.event_type:
		&"AD_LOADED":
			record("load", format, result.placement_id)
		&"AD_LOAD_FAILED":
			record("load_failed", format, result.placement_id, result.error_code)
		&"AD_SHOW_STARTED":
			record("impression", format, result.placement_id)
		&"AD_SHOW_FAILED":
			record("show_failed", format, result.placement_id, result.error_code)
		&"AD_DISMISSED":
			record("completed", format, result.placement_id)
		&"AD_REWARD_EARNED":
			record("reward_earned", format, result.placement_id, result.reward_type)

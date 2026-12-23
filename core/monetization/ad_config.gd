class_name AdConfig
extends Resource

enum AdEnvironment { DEVELOPMENT, STAGING, PRODUCTION }

@export var environment: AdEnvironment = AdEnvironment.DEVELOPMENT
@export var ads_enabled: bool = false
@export var rewarded_enabled: bool = false
@export var interstitial_enabled: bool = false
@export var banner_enabled: bool = false
@export var app_open_enabled: bool = false
@export var test_ads_enabled: bool = true
@export var mediation_enabled: bool = false
@export var production_ads_enabled: bool = false
## Local OS-27 gates; production online flags stay off until ops flip FEATURE_REWARDED_*.
@export var feature_rewarded_continue: bool = true
@export var feature_rewarded_double_score: bool = true
## Rewarded extra lives per run, counting a continue taken on the result screen; 0 turns the in-run offer off.
@export_range(0, 5, 1) var revives_per_run: int = 1
@export_range(0, 1000, 1) var interstitial_min_completed_runs: int = 3
## Eligible completed runs needed since the last interstitial; a missed one stays due.
@export_range(0, 100, 1) var interstitial_every_n_completed_runs: int = 5
@export_range(0, 86400, 1) var interstitial_min_interval_seconds: int = 120
@export_range(0, 20, 1) var interstitial_max_per_session: int = 4
@export_range(0, 100, 1) var interstitial_max_per_day: int = 12
## Skip interstitials for the first N completed eligible runs.
@export_range(0, 20, 1) var first_session_grace_runs: int = 2
@export_range(0, 100, 1) var rewarded_max_per_day: int = 8
@export_range(0, 86400, 1) var rewarded_cooldown_seconds: int = 60
@export_range(1, 120, 1) var load_timeout_seconds: int = 15
@export_range(0, 10, 1) var retry_max_attempts: int = 3
## Godot pixels reserved for an adaptive banner so layout does not jump on load.
@export_range(0, 400, 1) var banner_reserved_height: int = 100
## Who the app targets, as declared in Play Console: "adult", "mixed", "child" or "unknown" (unknown blocks ads).
@export_enum("unknown", "adult", "mixed", "child") var audience_classification: String = "unknown"
@export var android_admob_app_id: String = ""
@export var android_rewarded_ad_unit_id: String = ""
@export var android_interstitial_ad_unit_id: String = ""
@export var android_banner_ad_unit_id: String = ""
@export var ios_admob_app_id: String = ""
@export var ios_rewarded_ad_unit_id: String = ""
@export var ios_interstitial_ad_unit_id: String = ""
@export var ios_banner_ad_unit_id: String = ""


func has_production_configuration(platform: String) -> bool:
	if platform == "android":
		return not android_admob_app_id.is_empty()
	if platform == "ios":
		return not ios_admob_app_id.is_empty()
	return false

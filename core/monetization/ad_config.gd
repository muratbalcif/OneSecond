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
@export_range(0, 1000, 1) var interstitial_min_completed_runs: int = 5
@export_range(0, 86400, 1) var interstitial_min_interval_seconds: int = 180
@export_range(0, 20, 1) var interstitial_max_per_session: int = 4
@export_range(0, 100, 1) var interstitial_max_per_day: int = 12
@export_range(0, 20, 1) var first_session_grace_runs: int = 3
@export_range(0, 100, 1) var rewarded_max_per_day: int = 8
@export_range(0, 86400, 1) var rewarded_cooldown_seconds: int = 60
@export_range(1, 120, 1) var load_timeout_seconds: int = 15
@export_range(0, 10, 1) var retry_max_attempts: int = 3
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

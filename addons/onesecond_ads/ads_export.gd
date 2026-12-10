@tool
extends EditorExportPlugin

## Built by `plugins/monetization/android/build_plugin.sh`; versions match its build.gradle.
const LIBRARY: String = "onesecond_ads/bin/onesecond-monetization-release.aar"
const DEPENDENCIES: PackedStringArray = [
	"com.google.android.gms:play-services-ads:24.7.0",
	"com.google.android.ump:user-messaging-platform:3.2.0",
	# Play Console rejects AIDL-only billing; ship Billing Library 8+ (project target 9.1.0).
	"com.android.billingclient:billing:9.1.0",
	# OS-50: Play Games Services sign-in.
	"com.google.android.gms:play-services-games-v2:21.0.0",
	# OS-51: invite code from the Play Store install link.
	"com.android.installreferrer:installreferrer:2.2",
]
const AD_CONFIG_PATH: String = "res://data/monetization/ad_config.tres"


func _get_name() -> String:
	return "OneSecondAds"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	if not FileAccess.file_exists("res://addons/" + LIBRARY):
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Ads",
			"Ads bridge AAR is missing. Run plugins/monetization/android/build_plugin.sh.")
		return PackedStringArray()
	return PackedStringArray([LIBRARY])


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return DEPENDENCIES


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	var config := load(AD_CONFIG_PATH) as AdConfig
	if config == null or config.android_admob_app_id.is_empty():
		# The Mobile Ads SDK crashes at startup without an app ID, so the bridge must not ship without one.
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Ads",
			"android_admob_app_id is empty in %s." % AD_CONFIG_PATH)
		return ""
	return '<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s"/>' \
		% config.android_admob_app_id.xml_escape()

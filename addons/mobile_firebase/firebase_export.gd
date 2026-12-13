@tool
extends EditorExportPlugin

const CONFIG_PATH: String = "res://mobile/firebase/"
const IOS_FRAMEWORKS: Array[String] = ["FirebaseCore", "FirebaseCoreInternal", "GoogleUtilities", "FBLPromises",
	"FirebaseInstallations", "nanopb", "GoogleDataTransport", "FirebaseMessaging", "FirebaseCrashlytics",
	"FirebaseCoreExtension", "FirebaseRemoteConfigInterop", "FirebaseSessions", "Promises"]
const IOS_INITIALIZER: String = """
#include <dispatch/dispatch.h>
#include <objc/message.h>
#include <objc/runtime.h>

static void configure_one_second_firebase(void *) {
	Class app = objc_getClass("FIRApp");
	if (!app) {
		return;
	}
	auto default_app = reinterpret_cast<id (*)(Class, SEL)>(objc_msgSend);
	auto configure = reinterpret_cast<void (*)(Class, SEL)>(objc_msgSend);
	if (!default_app(app, sel_registerName("defaultApp"))) {
		configure(app, sel_registerName("configure"));
	}
}

__attribute__((constructor))
static void schedule_one_second_firebase() {
	dispatch_async_f(dispatch_get_main_queue(), nullptr, configure_one_second_firebase);
}
"""


func _get_name() -> String:
	return "OneSecondFirebaseCore"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid or platform is EditorExportPlatformIOS


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	# OS-40: firebase-messaging 25.0.x pairs with firebase-common 22.x; keep in sync with the bridge build.gradle.
	return PackedStringArray(["com.google.firebase:firebase-common:22.1.0", "com.google.firebase:firebase-messaging:25.0.1"])


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	return '<meta-data android:name="firebase_data_collection_default_enabled" android:value="false"/>'


func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	if features.has("android"):
		_configure_android()
	elif features.has("ios"):
		_configure_ios()


func _configure_android() -> void:
	var build: String = str(get_option("gradle_build/gradle_build_directory")).strip_edges()
	build = build.path_join("build") if not build.is_empty() else "res://android/build"
	var filename: String = build.path_join("res/values/onesecond_firebase.xml")
	if FileAccess.file_exists(filename):
		DirAccess.remove_absolute(filename)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH + "google-services.json"))
	if not data is Dictionary:
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Firebase", "Missing or invalid Android Firebase config.")
		return
	var package: String = str(get_option("package/unique_name"))
	for client: Dictionary in data.get("client", []):
		var info: Dictionary = client.get("client_info", {})
		if info.get("android_client_info", {}).get("package_name") != package:
			continue
		var keys: Array = client.get("api_key", [])
		if keys.is_empty():
			break
		var project: Dictionary = data.get("project_info", {})
		var values: Dictionary[String, String] = {
			"google_app_id": str(info.get("mobilesdk_app_id", "")),
			"google_api_key": str(keys[0].get("current_key", "")),
			"project_id": str(project.get("project_id", "")),
			"gcm_defaultSenderId": str(project.get("project_number", "")),
			"google_storage_bucket": str(project.get("storage_bucket", "")),
			"firebase_database_url": str(project.get("firebase_url", "")),
		}
		if values["google_app_id"].is_empty() or values["google_api_key"].is_empty() or values["project_id"].is_empty():
			break
		var output: String = '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
		for key: String in values:
			if not values[key].is_empty():
				output += '\t<string name="%s" translatable="false">%s</string>\n' % [key, values[key].xml_escape()]
		var file := FileAccess.open(filename, FileAccess.WRITE)
		if file != null:
			file.store_string(output + "</resources>\n")
			return
		break
	get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Firebase", "Unable to generate Firebase resources for the Android package. Check the config and Gradle template.")


func _configure_ios() -> void:
	var plist: String = CONFIG_PATH + "GoogleService-Info.plist"
	if _plist_string(plist, "BUNDLE_ID") != str(get_option("application/bundle_identifier")):
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Firebase", "GoogleService-Info.plist is missing or its bundle ID differs from the iOS preset.")
		return
	for framework: String in IOS_FRAMEWORKS:
		var path: String = CONFIG_PATH + "ios-sdk/" + framework + ".xcframework"
		if not FileAccess.file_exists(path.path_join("Info.plist")):
			get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Firebase", "Firebase iOS SDK is missing. Run tools/setup_mobile_firebase.sh ios.")
			return
	for framework: String in IOS_FRAMEWORKS:
		var path: String = CONFIG_PATH + "ios-sdk/" + framework + ".xcframework"
		add_apple_embedded_platform_framework(path)
		var privacy_bundle: String = path.path_join("ios-arm64/%s.framework/%s_Privacy.bundle" % [framework, framework])
		if DirAccess.dir_exists_absolute(privacy_bundle):
			add_apple_embedded_platform_bundle_file(privacy_bundle)
	add_apple_embedded_platform_bundle_file(plist)
	add_apple_embedded_platform_linker_flags("-ObjC -L$(DEVELOPER_DIR)/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/$(PLATFORM_NAME)")
	# Crash reports are on; FCM stays off until the player opts in. The bridge passes the APNs token itself (no swizzling).
	add_apple_embedded_platform_plist_content("<key>FirebaseDataCollectionDefaultEnabled</key><false/>"
		+ "<key>FirebaseCrashlyticsCollectionEnabled</key><true/>"
		+ "<key>FirebaseMessagingAutoInitEnabled</key><false/>"
		+ "<key>FirebaseAppDelegateProxyEnabled</key><false/>")
	add_apple_embedded_platform_cpp_code(IOS_INITIALIZER)


func _plist_string(path: String, key: String) -> String:
	var parser := XMLParser.new()
	if parser.open(path) != OK:
		return ""
	var previous_key: String = ""
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		match parser.get_node_name():
			"key":
				previous_key = parser.get_node_data() if parser.read() == OK and parser.get_node_type() == XMLParser.NODE_TEXT else ""
			"string":
				if previous_key == key and parser.read() == OK and parser.get_node_type() == XMLParser.NODE_TEXT:
					return parser.get_node_data()
	return ""

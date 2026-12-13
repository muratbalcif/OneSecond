class_name AndroidNotificationProvider
extends NotificationProvider

## Wraps the OneSecondNotifications bridge (Android plugin or iOS GDExtension): FCM, permission, local reminders.

const SINGLETON: String = "OneSecondNotifications"

var _plugin: Object


func _init() -> void:
	if Engine.has_singleton(SINGLETON):
		_plugin = Engine.get_singleton(SINGLETON)
		_plugin.connect("token_received", func(token: String) -> void: token_received.emit(token))
		_plugin.connect("token_failed", func(code: String) -> void: token_failed.emit(code))
		_plugin.connect("permission_result", func(status: String) -> void: permission_result.emit(status))
		_plugin.connect("message_received", func(json: String) -> void: message_received.emit(_parse(json)))
		_plugin.connect("notification_opened", func(json: String) -> void: notification_opened.emit(_parse(json)))


static func available() -> bool:
	return (OS.has_feature("android") or OS.has_feature("ios")) and Engine.has_singleton(SINGLETON)


func supported() -> bool:
	return _plugin != null


func platform() -> String:
	return "ios" if OS.has_feature("ios") else "android"


func initialize() -> void:
	if _plugin != null:
		_plugin.call("initialize")


func permission_status() -> String:
	return str(_plugin.call("permissionStatus")) if _plugin != null else "unsupported"


func request_permission() -> void:
	if _plugin != null:
		_plugin.call("requestPermission")
	else:
		super.request_permission()


func open_settings() -> void:
	if _plugin != null:
		_plugin.call("openSettings")


func fetch_token() -> void:
	if _plugin != null:
		_plugin.call("fetchToken")
	else:
		super.fetch_token()


func delete_token() -> void:
	if _plugin != null:
		_plugin.call("deleteToken")


func consume_launch_payload() -> Dictionary:
	return _parse(str(_plugin.call("consumeLaunchPayload"))) if _plugin != null else {}


func schedule_local(id: int, category: String, title: String, body: String, delay_seconds: int,
		payload: Dictionary) -> bool:
	if _plugin == null:
		return false
	return bool(_plugin.call("scheduleLocal", id, category, title, body, delay_seconds, JSON.stringify(payload)))


func cancel_local(id: int) -> void:
	if _plugin != null:
		_plugin.call("cancelLocal", id)


func cancel_all_local() -> void:
	if _plugin != null:
		_plugin.call("cancelAllLocal")


func clear_delivered() -> void:
	if _plugin != null:
		_plugin.call("clearDelivered")


func timezone_id() -> String:
	if _plugin != null:
		var zone: String = str(_plugin.call("timezoneId"))
		if not zone.is_empty():
			return zone
	return super.timezone_id()


static func _parse(json: String) -> Dictionary:
	if json.is_empty():
		return {}
	var data: Variant = JSON.parse_string(json)
	return data if data is Dictionary else {}

class_name NotificationProvider
extends RefCounted

## Platform push bridge. This base class is the disabled provider used on desktop, headless runs and iOS (until the
## APNs bridge ships, see OS40_IOS_APNS_SETUP.md): every call is a safe no-op and nothing is requested from the OS.

signal token_received(token: String)
signal token_failed(code: String)
signal permission_result(status: String)
signal message_received(payload: Dictionary)
signal notification_opened(payload: Dictionary)


func supported() -> bool:
	return false


func platform() -> String:
	return "unknown"


func initialize() -> void:
	pass


## "granted" | "denied" | "not_determined" | "unsupported"
func permission_status() -> String:
	return "unsupported"


func request_permission() -> void:
	permission_result.emit(permission_status())


func open_settings() -> void:
	pass


func fetch_token() -> void:
	token_failed.emit("UNSUPPORTED")


func delete_token() -> void:
	pass


func consume_launch_payload() -> Dictionary:
	return {}


func schedule_local(_id: int, _category: String, _title: String, _body: String, _delay_seconds: int,
		_payload: Dictionary) -> bool:
	return false


func cancel_local(_id: int) -> void:
	pass


func cancel_all_local() -> void:
	pass


func clear_delivered() -> void:
	pass


## IANA zone for server scheduling. Without a native bridge only whole-hour offsets map to Etc/GMT±N.
func timezone_id() -> String:
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0))
	if bias == 0 or bias % 60 != 0:
		return "UTC"
	var hours: int = bias / 60
	# Etc/GMT signs are inverted: UTC+3 is Etc/GMT-3.
	return "Etc/GMT%s%d" % ["-" if hours > 0 else "+", absi(hours)]

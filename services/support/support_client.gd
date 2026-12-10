class_name SupportClient
extends RefCounted

## OS-45 Support Center client: thin, typed wrappers over OnlineService.call_api plus the pure rules the UI and
## tests share. Never sends passwords, auth tokens or purchase tokens: the payload is built only from the form.

const CATEGORIES: Array[String] = ["TECHNICAL", "PURCHASE", "ACCOUNT", "PLAYER_REPORT", "FEEDBACK", "OTHER"]
const STATUSES: Array[String] = ["OPEN", "IN_PROGRESS", "WAITING_FOR_USER", "RESOLVED", "CLOSED"]
const SUBJECT_MIN: int = 3
const SUBJECT_MAX: int = 120
const DESCRIPTION_MIN: int = 10
const DESCRIPTION_MAX: int = 4000
const MAX_ATTACHMENT_BYTES: int = 600000
const MAX_IMAGE_SIDE: int = 1280


static func available() -> bool:
	return OnlineService.configured() and OnlineService.enabled("FEATURE_ONLINE_AUTH")


static func signed_in() -> bool:
	return not OnlineService.player.is_empty()


static func category_key(category: String) -> String:
	return "OS45_CATEGORY_" + category if category in CATEGORIES else "OS45_CATEGORY_OTHER"


static func status_key(status: String) -> String:
	return "OS45_STATUS_" + status if status in STATUSES else "OS45_STATUS_OPEN"


static func status_color(status: String) -> Color:
	match status:
		"WAITING_FOR_USER": return Color("#FBBF24")
		"RESOLVED": return Color("#30D982")
		"CLOSED": return Color("#8791B2")
		"IN_PROGRESS": return Color("#478BFF")
	return Color("#22E6EF")


## Empty string when valid, otherwise the localized error key.
static func validate(category: String, subject: String, description: String) -> String:
	if not category in CATEGORIES:
		return "OS45_ERR_CATEGORY"
	var s: int = subject.strip_edges().length()
	if s < SUBJECT_MIN or s > SUBJECT_MAX:
		return "OS45_ERR_SUBJECT"
	var d: int = description.strip_edges().length()
	if d < DESCRIPTION_MIN or d > DESCRIPTION_MAX:
		return "OS45_ERR_DESCRIPTION"
	return ""


## Diagnostics are attached only with explicit consent; nothing identifying beyond app/OS/device model.
static func diagnostics() -> Dictionary:
	return {
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"build": str(ProjectSettings.get_setting("application/config/build", "")),
		"platform": OS.get_name().to_lower(),
		"os_version": OS.get_version(),
		"device_model": OS.get_model_name(),
		"locale": TranslationServer.get_locale().left(8),
	}


static func ticket_payload(category: String, subject: String, description: String, screenshot: PackedByteArray,
		share_diagnostics: bool) -> Dictionary:
	var payload: Dictionary = {
		"category": category, "subject": subject.strip_edges(), "description": description.strip_edges(),
		"locale": "tr" if TranslationServer.get_locale().begins_with("tr") else "en",
		"share_diagnostics": share_diagnostics,
	}
	if share_diagnostics:
		payload["diagnostics"] = diagnostics()
	if not screenshot.is_empty():
		payload["screenshot"] = Marshalls.raw_to_base64(screenshot)
	return payload


## Re-encodes any PNG/JPEG as a JPEG (drops EXIF/location metadata) and scales it down until it fits the limit.
## Returns empty bytes when the file is not a readable image.
static func prepare_screenshot(raw: PackedByteArray) -> PackedByteArray:
	var image := Image.new()
	var png: bool = raw.size() > 8 and raw[0] == 0x89 and raw[1] == 0x50
	var jpeg: bool = raw.size() > 3 and raw[0] == 0xFF and raw[1] == 0xD8
	if not (png or jpeg):
		return PackedByteArray()
	var loaded: Error = image.load_png_from_buffer(raw) if png else image.load_jpg_from_buffer(raw)
	if loaded != OK or image.is_empty():
		return PackedByteArray()
	var side: int = MAX_IMAGE_SIDE
	for attempt: int in range(4):
		var scale: float = minf(1.0, float(side) / float(maxi(image.get_width(), image.get_height())))
		var copy: Image = image.duplicate() as Image
		if scale < 1.0:
			copy.resize(maxi(1, roundi(image.get_width() * scale)), maxi(1, roundi(image.get_height() * scale)), Image.INTERPOLATE_BILINEAR)
		var out: PackedByteArray = copy.save_jpg_to_buffer(0.75)
		if out.size() <= MAX_ATTACHMENT_BYTES:
			return out
		side = roundi(side * 0.7)
	return PackedByteArray()


static func error_key(reply: OnlineHttp.Reply) -> String:
	match reply.code:
		"OFFLINE", "NETWORK_ERROR": return "OS10_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS45_ERR_UNAVAILABLE"
		"RATE_LIMITED": return "OS45_ERR_RATE_LIMITED"
		"TOO_MANY_OPEN_TICKETS": return "OS45_ERR_TOO_MANY_OPEN"
		"TICKET_CLOSED": return "OS45_ERR_TICKET_CLOSED"
		"ATTACHMENT_INVALID": return "OS45_ERR_ATTACHMENT"
		"TICKET_NOT_FOUND": return "OS45_ERR_NOT_FOUND"
		"INVALID_REQUEST": return "OS45_ERR_INVALID"
	return "OS10_REQUEST_FAILED"


## Everyone can contact support: players without an account get the existing guest session first.
static func ensure_session() -> bool:
	return signed_in() or await OnlineService.sign_in()


static func _call(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET, payload: Dictionary = {}) -> OnlineHttp.Reply:
	if not await ensure_session():
		var failed := OnlineHttp.Reply.new()
		failed.code = "AUTH_REQUIRED"
		return failed
	return await OnlineService.call_api(path, method, payload)


static func list() -> OnlineHttp.Reply:
	return await _call("/support/tickets")


static func create(payload: Dictionary) -> OnlineHttp.Reply:
	return await _call("/support/tickets", HTTPClient.METHOD_POST, payload)


static func detail(id: String) -> OnlineHttp.Reply:
	return await _call("/support/tickets/" + id.uri_encode())


static func reply(id: String, body: String) -> OnlineHttp.Reply:
	return await _call("/support/tickets/%s/messages" % id.uri_encode(), HTTPClient.METHOD_POST,
		{"body": body.strip_edges()})


static func close(id: String) -> OnlineHttp.Reply:
	return await _call("/support/tickets/%s/close" % id.uri_encode(), HTTPClient.METHOD_POST)

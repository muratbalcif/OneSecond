class_name PlayerIdentity
extends RefCounted
## OS-44: one formatter for every opponent/friend name. Never returns null, "<null>", "null" or "".
## Order: resolved display name → nickname → username → friend code → localized fallback.

const NAME_KEYS: Array[String] = ["display_name", "displayName", "nickname", "username", "public_code", "publicCode"]


static func display_name(item: Variant, fallback_key: String = "OS10_ANONYMOUS") -> String:
	if item is Dictionary:
		for key: String in NAME_KEYS:
			var text := clean(item.get(key))
			if not text.is_empty():
				return text
	return TranslationServer.translate(fallback_key)


## Text value or "" for null/non-string/placeholder values coming from JSON.
static func clean(value: Variant) -> String:
	if not (value is String or value is StringName):
		return ""
	var text := String(value).strip_edges()
	return "" if text in ["null", "<null>", "undefined"] else text


static func handle(item: Variant) -> String:
	var username := clean(item.get("username")) if item is Dictionary else ""
	return "@" + username if not username.is_empty() else ""


static func is_bot(item: Variant) -> bool:
	return item is Dictionary and (bool(item.get("is_bot", false)) or str(item.get("kind", "")) == "BOT")

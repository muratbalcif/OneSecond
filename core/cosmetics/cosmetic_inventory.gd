class_name CosmeticInventory
extends RefCounted

const SCHEMA_VERSION: int = 1
const OWNERSHIP_SCOPES: Array[String] = ["LOCAL_ONLY", "SERVER_CONFIRMED"]
const LEGACY_ID_MAP: Dictionary[String, String] = {
	"badge_consistent": "badge_reflex",
	"badge_dedicated": "badge_weekly",
	"avatar_sunrise": "avatar_sun",
	"title_master": "title_grandmaster",
}

var _entitlements: Dictionary[String, Dictionary] = {}


func _init(payload: Dictionary = {}) -> void:
	var raw: Variant = payload.get("entitlements", {})
	if not raw is Dictionary:
		return
	for raw_id: Variant in raw:
		if not raw_id is String or not raw[raw_id] is Dictionary:
			continue
		var id_pattern := RegEx.new()
		id_pattern.compile("^[a-z][a-z0-9_]{2,63}$")
		if id_pattern.search(raw_id) == null:
			continue
		var entry: Dictionary = raw[raw_id].duplicate(true)
		entry["entitlement_id"] = str(entry.get("entitlement_id", raw_id))
		entry["cosmetic_id"] = str(entry.get("cosmetic_id", raw_id))
		entry["ownership_scope"] = str(entry.get("ownership_scope", "LOCAL_ONLY"))
		if entry["ownership_scope"] not in OWNERSHIP_SCOPES:
			entry["ownership_scope"] = "LOCAL_ONLY"
		_entitlements[raw_id] = entry


func owns(cosmetic_id: String, catalog: Resource) -> bool:
	var definition: CosmeticDefinition = catalog.get_item(cosmetic_id) as CosmeticDefinition
	if definition != null and definition.unlock_policy == CosmeticDefinition.UnlockPolicy.DEFAULT:
		return true
	if _entitlements.has(cosmetic_id):
		return true
	for legacy_id: String in LEGACY_ID_MAP:
		if LEGACY_ID_MAP[legacy_id] == cosmetic_id and _entitlements.has(legacy_id):
			return true
	return false


func display_id(cosmetic_id: String) -> String:
	return LEGACY_ID_MAP.get(cosmetic_id, cosmetic_id)


func grant(cosmetic_id: String, source: String, transaction_id: String, ownership_scope: String,
		catalog_version: int, acquired_at: int) -> bool:
	if _entitlements.has(cosmetic_id) or ownership_scope not in OWNERSHIP_SCOPES:
		return false
	var id_pattern := RegEx.new()
	id_pattern.compile("^[a-z][a-z0-9_]{2,63}$")
	if id_pattern.search(cosmetic_id) == null or source.is_empty() or source.length() > 48 \
			or transaction_id.is_empty() or transaction_id.length() > 180 \
			or catalog_version < 1 or acquired_at <= 0:
		return false
	_entitlements[cosmetic_id] = {
		"entitlement_id": cosmetic_id,
		"cosmetic_id": cosmetic_id,
		"acquisition_source": source,
		"acquired_at": acquired_at,
		"source_transaction_id": transaction_id,
		"ownership_scope": ownership_scope,
		"catalog_version": catalog_version,
	}
	return true


func entitlements() -> Dictionary[String, Dictionary]:
	return _entitlements.duplicate(true)


func export_data() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "entitlements": _entitlements.duplicate(true)}

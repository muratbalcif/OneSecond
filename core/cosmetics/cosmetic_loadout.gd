class_name CosmeticLoadout
extends RefCounted

const SCHEMA_VERSION: int = 1
const DEFAULTS: Dictionary[String, String] = {
	"theme_id": "theme_original",
	"shape_pack_id": "shape_classic",
	"effect_pack_id": "effect_default",
	"sound_pack_id": "sound_default",
	"avatar_id": "avatar_default",
	"frame_id": "frame_default",
	"title_id": "title_rookie",
}

var theme_id: String = "theme_original"
var shape_pack_id: String = "shape_classic"
var effect_pack_id: String = "effect_default"
var sound_pack_id: String = "sound_default"
var avatar_id: String = "avatar_default"
var frame_id: String = "frame_default"
var title_id: String = "title_rookie"
var badge_ids: Array[String] = ["badge_rookie"]


func _init(payload: Dictionary = {}) -> void:
	if payload.has("theme_id"): theme_id = str(payload["theme_id"])
	if payload.has("shape_pack_id"): shape_pack_id = str(payload["shape_pack_id"])
	if payload.has("effect_pack_id"): effect_pack_id = str(payload["effect_pack_id"])
	if payload.has("sound_pack_id"): sound_pack_id = str(payload["sound_pack_id"])
	if payload.has("avatar_id"): avatar_id = str(payload["avatar_id"])
	if payload.has("frame_id"): frame_id = str(payload["frame_id"])
	if payload.has("title_id"): title_id = str(payload["title_id"])
	badge_ids.clear()
	var raw_badges: Variant = payload.get("badge_ids", ["badge_rookie"])
	if raw_badges is Array:
		for badge: Variant in raw_badges:
			if badge is String and not badge_ids.has(badge) and badge_ids.size() < 3:
				badge_ids.append(badge)
	if badge_ids.is_empty():
		badge_ids.append("badge_rookie")


func equip(cosmetic_id: String, catalog: Resource, inventory: CosmeticInventory) -> bool:
	var definition: CosmeticDefinition = catalog.get_item(cosmetic_id) as CosmeticDefinition
	if definition == null or not inventory.owns(cosmetic_id, catalog):
		return false
	match definition.category:
		CosmeticDefinition.Category.THEME: theme_id = cosmetic_id
		CosmeticDefinition.Category.SHAPE: shape_pack_id = cosmetic_id
		CosmeticDefinition.Category.EFFECT: effect_pack_id = cosmetic_id
		CosmeticDefinition.Category.SOUND: sound_pack_id = cosmetic_id
		CosmeticDefinition.Category.AVATAR: avatar_id = cosmetic_id
		CosmeticDefinition.Category.FRAME: frame_id = cosmetic_id
		CosmeticDefinition.Category.TITLE: title_id = cosmetic_id
		CosmeticDefinition.Category.BADGE:
			if badge_ids.size() >= 3 and not badge_ids.has(cosmetic_id):
				return false
			if not badge_ids.has(cosmetic_id):
				badge_ids.append(cosmetic_id)
	return true


func set_badges(values: Array[String], catalog: Resource, inventory: CosmeticInventory) -> bool:
	if values.size() > 3:
		return false
	var validated: Array[String] = []
	for id: String in values:
		var definition: CosmeticDefinition = catalog.get_item(id) as CosmeticDefinition
		if definition == null or definition.category != CosmeticDefinition.Category.BADGE \
				or not inventory.owns(id, catalog) or validated.has(id):
			return false
		validated.append(id)
	if validated.is_empty():
		validated.append("badge_rookie")
	badge_ids = validated
	return true


func validate(inventory: CosmeticInventory, catalog: Resource) -> bool:
	var valid: bool = true
	for field: String in DEFAULTS:
		var id: String = str(get(field))
		var definition: CosmeticDefinition = catalog.get_item(id) as CosmeticDefinition
		if definition == null or not inventory.owns(id, catalog):
			set(field, DEFAULTS[field])
			valid = false
	var valid_badges: Array[String] = []
	for id: String in badge_ids:
		var definition: CosmeticDefinition = catalog.get_item(id) as CosmeticDefinition
		if definition != null and definition.category == CosmeticDefinition.Category.BADGE \
				and inventory.owns(id, catalog) and valid_badges.size() < 3:
			valid_badges.append(id)
		else:
			valid = false
	badge_ids = valid_badges if not valid_badges.is_empty() else ["badge_rookie"]
	return valid


func reset() -> void:
	theme_id = DEFAULTS["theme_id"]
	shape_pack_id = DEFAULTS["shape_pack_id"]
	effect_pack_id = DEFAULTS["effect_pack_id"]
	sound_pack_id = DEFAULTS["sound_pack_id"]
	avatar_id = DEFAULTS["avatar_id"]
	frame_id = DEFAULTS["frame_id"]
	title_id = DEFAULTS["title_id"]
	badge_ids = ["badge_rookie"]


func to_dictionary() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"theme_id": theme_id,
		"shape_pack_id": shape_pack_id,
		"effect_pack_id": effect_pack_id,
		"sound_pack_id": sound_pack_id,
		"avatar_id": avatar_id,
		"frame_id": frame_id,
		"title_id": title_id,
		"badge_ids": badge_ids.duplicate(),
	}

class_name ShopProductIcons
extends RefCounted

const COSMETIC_ICON_DIR := "res://assets/cosmetics/icons/"
const SHOP_PRODUCT_DIR := "res://assets/shop/products/"

static var _cache: Dictionary = {}


static func cosmetic_path(cosmetic_id: String) -> String:
	return COSMETIC_ICON_DIR + cosmetic_id + ".svg"


static func iap_path(product_id: String) -> String:
	return SHOP_PRODUCT_DIR + product_id + ".svg"


static func bundle_path(bundle_id: String) -> String:
	return SHOP_PRODUCT_DIR + "bundle_" + bundle_id + ".svg"


static func path_for_offer(offer_id: String) -> String:
	if offer_id.begins_with("onesecond_"):
		return iap_path(offer_id)
	if offer_id.ends_with("_COLLECTION") or ResourceLoader.exists(bundle_path(offer_id)):
		var bundle := bundle_path(offer_id)
		if ResourceLoader.exists(bundle):
			return bundle
	return cosmetic_path(offer_id)


static func texture_for(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var texture: Texture2D = load(path) as Texture2D
	if texture != null:
		_cache[path] = texture
	return texture


static func texture_for_offer(offer_id: String) -> Texture2D:
	return texture_for(path_for_offer(offer_id))


static func clear_cache() -> void:
	_cache.clear()


static func missing_paths(offer_ids: PackedStringArray) -> PackedStringArray:
	var missing := PackedStringArray()
	for offer_id: String in offer_ids:
		var path: String = path_for_offer(offer_id)
		if path.is_empty() or not ResourceLoader.exists(path):
			missing.append(offer_id)
	return missing

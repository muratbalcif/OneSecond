class_name CosmeticCatalog
extends Resource

const EXPECTED_COUNT: int = 120
const CATALOG_VERSION: int = 1
const EXPECTED_CATEGORY_COUNTS: Dictionary = {0: 15, 1: 10, 2: 10, 3: 5, 4: 30, 5: 15, 6: 20, 7: 15}
const EXPECTED_BUNDLES: Array[String] = ["CYBER_COLLECTION", "GALAXY_COLLECTION", "RETRO_COLLECTION", "ROYAL_COLLECTION"]

@export_range(1, 100000, 1) var catalog_version: int = CATALOG_VERSION
@export var definition_paths: PackedStringArray = PackedStringArray()
@export var bundle_paths: PackedStringArray = PackedStringArray()

var _items: Dictionary[String, CosmeticDefinition] = {}
var _bundles: Array[ShopBundle] = []
var bundles: Array[ShopBundle]:
	get:
		_load_resources()
		return _bundles.duplicate()


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	_load_resources()
	if catalog_version < 1:
		errors.append("catalog version must be positive")
	if _items.size() != EXPECTED_COUNT:
		errors.append("expected %d definitions, got %d" % [EXPECTED_COUNT, _items.size()])
	for category: int in EXPECTED_CATEGORY_COUNTS:
		var count: int = items_for_category(category as CosmeticDefinition.Category).size()
		if count != EXPECTED_CATEGORY_COUNTS[category]:
			errors.append("category %d expected %d items, got %d" % [category, EXPECTED_CATEGORY_COUNTS[category], count])
	for path: String in definition_paths:
		var value: Resource = load(path)
		if not value is CosmeticDefinition:
			errors.append("invalid definition resource: " + path)
			continue
		var definition: CosmeticDefinition = value
		for issue: String in definition.validate_definition():
			errors.append("%s: %s" % [definition.cosmetic_id, issue])
		var asset: Resource = load(definition.asset_reference)
		match definition.category:
			CosmeticDefinition.Category.THEME:
				if not asset is ThemeDefinition or asset.theme_id != definition.cosmetic_id:
					errors.append("%s: invalid theme resource" % definition.cosmetic_id)
			CosmeticDefinition.Category.SHAPE:
				if not asset is ShapeSkinDefinition or asset.skin_id != definition.cosmetic_id:
					errors.append("%s: invalid shape resource" % definition.cosmetic_id)
			CosmeticDefinition.Category.EFFECT:
				if not asset is EffectPackDefinition or asset.pack_id != definition.cosmetic_id:
					errors.append("%s: invalid effect resource" % definition.cosmetic_id)
			CosmeticDefinition.Category.SOUND:
				if not asset is SoundPackDefinition or asset.pack_id != definition.cosmetic_id:
					errors.append("%s: invalid sound resource" % definition.cosmetic_id)
				elif (asset as SoundPackDefinition).event_streams.size() != SoundPackDefinition.EVENTS.size():
					errors.append("%s: sound pack is missing events" % definition.cosmetic_id)
			_:
				if not asset is Texture2D:
					errors.append("%s: profile cosmetic preview is not an image" % definition.cosmetic_id)
	var bundle_ids: Array[String] = []
	for bundle: ShopBundle in bundles:
		bundle_ids.append(bundle.bundle_id)
		if bundle.item_ids.is_empty() or bundle.price_sc <= 0:
			errors.append("%s: invalid bundle price or contents" % bundle.bundle_id)
		for id: String in bundle.item_ids:
			if not _items.has(id):
				errors.append("%s: unknown bundle item %s" % [bundle.bundle_id, id])
	bundle_ids.sort()
	var expected_bundles: Array[String] = EXPECTED_BUNDLES.duplicate()
	expected_bundles.sort()
	if bundle_ids != expected_bundles:
		errors.append("bundle definitions do not match the initial catalog contract")
	return errors


func get_item(cosmetic_id: String) -> CosmeticDefinition:
	_load_resources()
	return _items.get(cosmetic_id) as CosmeticDefinition


func items_for_category(category: CosmeticDefinition.Category) -> Array[CosmeticDefinition]:
	_load_resources()
	var result: Array[CosmeticDefinition] = []
	for path: String in definition_paths:
		var definition: CosmeticDefinition = load(path) as CosmeticDefinition
		if definition != null and definition.category == category:
			result.append(definition)
	return result


func all_items() -> Array[CosmeticDefinition]:
	_load_resources()
	var result: Array[CosmeticDefinition] = []
	for path: String in definition_paths:
		var definition: CosmeticDefinition = load(path) as CosmeticDefinition
		if definition != null:
			result.append(definition)
	return result


func _load_resources() -> void:
	if _items.size() == definition_paths.size() and _bundles.size() == bundle_paths.size():
		return
	_items.clear()
	_bundles.clear()
	for path: String in definition_paths:
		var definition: CosmeticDefinition = load(path) as CosmeticDefinition
		if definition != null and not definition.cosmetic_id.is_empty():
			_items[definition.cosmetic_id] = definition
	for path: String in bundle_paths:
		var bundle: ShopBundle = load(path) as ShopBundle
		if bundle != null:
			_bundles.append(bundle)

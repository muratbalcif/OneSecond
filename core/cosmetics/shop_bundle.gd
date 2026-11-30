class_name ShopBundle
extends Resource

@export var bundle_id: String = ""
@export var title_key: String = ""
@export var description_key: String = ""
@export var item_ids: PackedStringArray = PackedStringArray()
@export_range(1, 100000, 1) var price_sc: int = 1
@export_range(1, 100000, 1) var catalog_version: int = 1
@export var enabled: bool = true


func price_for_unowned(catalog: CosmeticCatalog, owned: Dictionary) -> int:
	var total_value: int = 0
	for item_id: String in item_ids:
		if owned.has(item_id):
			continue
		var item: CosmeticDefinition = catalog.get_item(item_id)
		if item == null or item.unlock_policy not in [CosmeticDefinition.UnlockPolicy.COIN_PURCHASE,
				CosmeticDefinition.UnlockPolicy.BUNDLE]:
			continue
		total_value += item.price_sc
	return mini(price_sc, total_value)

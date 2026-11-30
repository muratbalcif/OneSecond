class_name MonetizationProductCatalog
extends Resource

@export var catalog_version: int = 1
@export var mock_prices_enabled: bool = false
@export var product_ids: PackedStringArray = PackedStringArray()
@export var products: Array[PurchaseProduct] = []


func get_product(product_id: String) -> PurchaseProduct:
	for product: PurchaseProduct in products:
		if product.product_id == product_id:
			return product
	return null

class_name PurchaseProduct
extends Resource

@export var product_id: String = ""
@export var product_type: String = ""
@export var entitlement_ids: PackedStringArray = PackedStringArray()
@export var coin_amount: int = 0
@export var display_name_key: StringName = &""
@export var description_key: StringName = &""
@export var enabled: bool = true

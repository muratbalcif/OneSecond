class_name CosmeticDefinition
extends Resource

enum Category { THEME, SHAPE, EFFECT, SOUND, AVATAR, FRAME, TITLE, BADGE }
enum Rarity { COMMON, RARE, EPIC, LEGENDARY }
enum UnlockPolicy { DEFAULT, COIN_PURCHASE, PLAYER_LEVEL, ACHIEVEMENT, DAILY_REWARD, WEEKLY_REWARD, SEASON_REWARD, BUNDLE }
enum AvailabilityPolicy { ALWAYS, EVENT, SEASON, DISABLED }

@export var cosmetic_id: String = ""
@export var category: Category = Category.THEME
@export var rarity: Rarity = Rarity.COMMON
@export var title_key: String = ""
@export var description_key: String = ""
@export var asset_reference: String = ""
@export var preview_reference: String = ""
@export var unlock_policy: UnlockPolicy = UnlockPolicy.DEFAULT
@export_range(0, 100000, 1) var price_sc: int = 0
@export_range(1, 100, 1) var required_player_level: int = 1
@export var required_achievement_id: String = ""
@export var availability_policy: AvailabilityPolicy = AvailabilityPolicy.ALWAYS
@export_range(1, 100000, 1) var catalog_version: int = 1
@export var enabled: bool = true
@export_range(0, 10000, 1) var sort_order: int = 0


func category_key() -> String:
	return Category.keys()[category].to_snake_case()


func rarity_key() -> String:
	return Rarity.keys()[rarity].to_snake_case()


func policy_key() -> String:
	return UnlockPolicy.keys()[unlock_policy].to_snake_case()


func validate_definition() -> PackedStringArray:
	var errors := PackedStringArray()
	var id_pattern := RegEx.new()
	id_pattern.compile("^[a-z][a-z0-9_]{2,63}$")
	if id_pattern.search(cosmetic_id) == null:
		errors.append("invalid cosmetic_id")
	if title_key.is_empty() or description_key.is_empty():
		errors.append("missing localization keys")
	if asset_reference.is_empty() or not ResourceLoader.exists(asset_reference):
		errors.append("missing asset resource")
	if preview_reference.is_empty() or not ResourceLoader.exists(preview_reference):
		errors.append("missing preview resource")
	if unlock_policy == UnlockPolicy.DEFAULT and price_sc != 0:
		errors.append("default cosmetic must be free")
	if unlock_policy == UnlockPolicy.COIN_PURCHASE and price_sc <= 0:
		errors.append("coin purchase must have positive price")
	if category < Category.THEME or category > Category.BADGE:
		errors.append("unsupported category")
	if rarity < Rarity.COMMON or rarity > Rarity.LEGENDARY:
		errors.append("unsupported rarity")
	if catalog_version < 1 or sort_order < 0:
		errors.append("invalid catalog version or sort order")
	if unlock_policy == UnlockPolicy.ACHIEVEMENT and required_achievement_id.is_empty():
		errors.append("achievement policy requires an achievement ID")
	if unlock_policy != UnlockPolicy.ACHIEVEMENT and not required_achievement_id.is_empty():
		errors.append("unexpected achievement ID")
	if unlock_policy == UnlockPolicy.PLAYER_LEVEL and required_player_level <= 1:
		errors.append("level policy requires a level above one")
	return errors

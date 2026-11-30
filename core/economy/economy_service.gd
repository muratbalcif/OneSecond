class_name EconomyService
extends RefCounted

const IDEMPOTENCY_PATTERN: String = "^[A-Za-z0-9_-]{8,96}$"
const RESULT_SUCCESS: String = "SUCCESS"
const RESULT_ALREADY_OWNED: String = "ALREADY_OWNED"
const RESULT_INSUFFICIENT_FUNDS: String = "INSUFFICIENT_FUNDS"
const RESULT_ITEM_UNAVAILABLE: String = "ITEM_UNAVAILABLE"
const RESULT_REQUIREMENT_NOT_MET: String = "REQUIREMENT_NOT_MET"
const RESULT_SYNC_REQUIRED: String = "SYNC_REQUIRED"
const RESULT_TRANSACTION_FAILED: String = "TRANSACTION_FAILED"

var rewards: CurrencyRewardCalculator = CurrencyRewardCalculator.new()


func purchase(offer_id: String, idempotency_key: String, catalog: Resource, inventory_payload: Dictionary,
		economy_payload: Dictionary, player_level: int, achievements: Array, now: int,
		server_confirmed: bool = false) -> Dictionary:
	if server_confirmed:
		return _result(RESULT_SYNC_REQUIRED, inventory_payload, economy_payload)
	var id_pattern := RegEx.new()
	id_pattern.compile(IDEMPOTENCY_PATTERN)
	if id_pattern.search(idempotency_key) == null or now <= 0 or catalog == null:
		return _result(RESULT_TRANSACTION_FAILED, inventory_payload, economy_payload)
	var receipts: Variant = economy_payload.get("purchase_receipts", {})
	if receipts is Dictionary and receipts.has(idempotency_key):
		var previous: Dictionary = receipts[idempotency_key]
		if previous.get("offer_id") != offer_id:
			return _result(RESULT_TRANSACTION_FAILED, inventory_payload, economy_payload)
		var replay := previous.duplicate(true)
		replay["status"] = RESULT_SUCCESS
		replay["duplicate"] = true
		replay["inventory"] = inventory_payload.duplicate(true)
		replay["economy"] = economy_payload.duplicate(true)
		return replay

	var inventory := CosmeticInventory.new(inventory_payload)
	var bought: Array[String] = []
	var price: int = 0
	var source: String = "cosmetic_purchase"
	var definition: CosmeticDefinition = catalog.get_item(offer_id) as CosmeticDefinition
	if definition != null:
		if not definition.enabled or definition.availability_policy != CosmeticDefinition.AvailabilityPolicy.ALWAYS:
			return _result(RESULT_ITEM_UNAVAILABLE, inventory_payload, economy_payload)
		if inventory.owns(offer_id, catalog):
			return _result(RESULT_ALREADY_OWNED, inventory_payload, economy_payload)
		if not _eligible(definition, player_level, achievements):
			return _result(RESULT_REQUIREMENT_NOT_MET, inventory_payload, economy_payload)
		if definition.unlock_policy not in [CosmeticDefinition.UnlockPolicy.COIN_PURCHASE,
				CosmeticDefinition.UnlockPolicy.DEFAULT]:
			return _result(RESULT_ITEM_UNAVAILABLE, inventory_payload, economy_payload)
		price = definition.price_sc
		bought.append(offer_id)
	else:
		var bundle: ShopBundle = _find_bundle(catalog, offer_id)
		if bundle == null or not bundle.enabled or bundle.catalog_version != _catalog_version(catalog):
			return _result(RESULT_ITEM_UNAVAILABLE, inventory_payload, economy_payload)
		for item_id: String in bundle.item_ids:
			var item: CosmeticDefinition = catalog.get_item(item_id) as CosmeticDefinition
			if item == null or not item.enabled or item.availability_policy != CosmeticDefinition.AvailabilityPolicy.ALWAYS:
				return _result(RESULT_ITEM_UNAVAILABLE, inventory_payload, economy_payload)
			if not inventory.owns(item_id, catalog):
				if not _eligible(item, player_level, achievements) or item.unlock_policy not in [
						CosmeticDefinition.UnlockPolicy.COIN_PURCHASE, CosmeticDefinition.UnlockPolicy.BUNDLE]:
					return _result(RESULT_REQUIREMENT_NOT_MET, inventory_payload, economy_payload)
				bought.append(item_id)
		if bought.is_empty():
			return _result(RESULT_ALREADY_OWNED, inventory_payload, economy_payload)
		price = bundle.price_for_unowned(catalog, inventory.entitlements())
		source = "cosmetic_bundle"
	if price <= 0:
		return _result(RESULT_ITEM_UNAVAILABLE, inventory_payload, economy_payload)

	var working_economy: Dictionary = economy_payload.duplicate(true)
	var ledger_payload: Variant = working_economy.get("ledger", {})
	var ledger := CurrencyLedger.new(ledger_payload if ledger_payload is Dictionary else {})
	var purchase_id: String = "purchase:" + idempotency_key
	var spend := {
		"transaction_id": purchase_id,
		"player_id": str(economy_payload.get("local_profile_id", "local")),
		"currency_code": "SC",
		"transaction_type": "SPEND",
		"amount": price,
		"source_type": source,
		"source_id": offer_id,
		"created_at": now,
		"schema_version": 1,
		"synchronization_status": "LOCAL_ONLY",
	}
	if not ledger.apply(spend):
		var status: String = RESULT_INSUFFICIENT_FUNDS if price > ledger.balance() else RESULT_TRANSACTION_FAILED
		return _result(status, inventory_payload, economy_payload)

	for item_id: String in bought:
		if not inventory.grant(item_id, source, purchase_id, "LOCAL_ONLY", _catalog_version(catalog), now):
			return _result(RESULT_TRANSACTION_FAILED, inventory_payload, economy_payload)
	working_economy["schema_version"] = 1
	working_economy["ledger"] = ledger.export_data()
	var receipts_value: Variant = working_economy.get("purchase_receipts", {})
	var purchase_receipts: Dictionary = receipts_value if receipts_value is Dictionary else {}
	var receipt := {
		"offer_id": offer_id,
		"transaction_id": purchase_id,
		"purchased_items": bought.duplicate(),
		"price_sc": price,
		"wallet_balance": ledger.balance(),
		"catalog_version": _catalog_version(catalog),
		"created_at": now,
	}
	purchase_receipts[idempotency_key] = receipt
	working_economy["purchase_receipts"] = purchase_receipts
	var result: Dictionary = _result(RESULT_SUCCESS, inventory.export_data(), working_economy)
	result.merge(receipt, true)
	result["status"] = RESULT_SUCCESS
	return result


func reward_for(event: StringName) -> int:
	return rewards.reward_for(event)


func mission_reward(period: StringName, stable_seed: int) -> int:
	return rewards.mission_reward(period, stable_seed)


func _eligible(item: CosmeticDefinition, player_level: int, achievements: Array) -> bool:
	if player_level < item.required_player_level:
		return false
	if item.unlock_policy == CosmeticDefinition.UnlockPolicy.PLAYER_LEVEL and player_level < item.required_player_level:
		return false
	if item.unlock_policy == CosmeticDefinition.UnlockPolicy.ACHIEVEMENT:
		return achievements.has(item.required_achievement_id)
	return true


func _find_bundle(catalog: Resource, identifier: String) -> ShopBundle:
	for bundle: ShopBundle in catalog.bundles:
		if bundle.bundle_id == identifier:
			return bundle
	return null


func _catalog_version(catalog: Resource) -> int:
	if catalog is CosmeticCatalog:
		return (catalog as CosmeticCatalog).catalog_version
	return 0


func _result(status: String, inventory: Dictionary, economy: Dictionary) -> Dictionary:
	var ledger_payload: Variant = economy.get("ledger", {})
	var ledger := CurrencyLedger.new(ledger_payload if ledger_payload is Dictionary else {})
	return {"status": status, "price_sc": 0, "wallet_balance": ledger.balance(),
		"inventory": inventory.duplicate(true), "economy": economy.duplicate(true), "purchased_items": []}

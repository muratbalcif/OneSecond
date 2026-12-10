extends Node

signal changed
signal purchase_completed(result: Dictionary)

const CATALOG_PATH: String = "res://data/cosmetics/catalog.tres"
const DEFAULT_LOADOUT: Dictionary = {
	"theme_id": "theme_original", "shape_pack_id": "shape_classic",
	"effect_pack_id": "effect_default", "sound_pack_id": "sound_default",
	"avatar_id": "avatar_default", "frame_id": "frame_default",
	"title_id": "title_rookie", "badge_ids": [],
}

var catalog: CosmeticCatalog
var inventory: CosmeticInventory
var loadout: CosmeticLoadout
var economy: Dictionary = {"schema_version": 1, "ledger": {"schema_version": 1, "transactions": [], "archived_transactions": [], "transaction_digests": {}}, "purchase_receipts": {}}
var _service: EconomyService = EconomyService.new()
var _active_theme: Theme


func _ready() -> void:
	catalog = load(CATALOG_PATH) as CosmeticCatalog
	if catalog == null:
		push_error("Cosmetic catalog could not be loaded")
		return
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	economy = SaveService.store.economy_payload()
	if economy.is_empty():
		economy = {"schema_version": 1, "ledger": {"schema_version": 1, "transactions": [], "archived_transactions": [], "transaction_digests": {}}, "purchase_receipts": {}}
	var ledger_value: Variant = economy.get("ledger", {})
	var ledger := CurrencyLedger.new(ledger_value if ledger_value is Dictionary else {})
	if not ledger.export_data().get("transaction_digests", {}).has("starter:local-profile"):
		ledger.apply({"transaction_id": "starter:local-profile", "player_id": "local-profile", "currency_code": "SC",
			"transaction_type": "EARN", "amount": 200, "source_type": "initial_profile", "source_id": "local-profile",
			"created_at": maxi(1, int(Time.get_unix_time_from_system())), "schema_version": 1,
			"synchronization_status": "LOCAL_ONLY"})
		economy["ledger"] = ledger.export_data()
	var entitlements: Dictionary = cosmetics.get("inventory", {}).get("entitlements", {}) if cosmetics.get("inventory", {}) is Dictionary else {}
	var legacy: Dictionary = ProgressionService.progression.data.get("cosmetic_entitlements", {})
	for legacy_id: String in legacy:
		if not entitlements.has(legacy_id):
			var value: Variant = legacy[legacy_id]
			entitlements[legacy_id] = value.duplicate(true) if value is Dictionary else {"cosmetic_id": legacy_id}
	if cosmetics.is_empty():
		cosmetics = {"schema_version": 1, "inventory": {"schema_version": 1, "entitlements": entitlements},
			"equipped_loadout": DEFAULT_LOADOUT.duplicate(true), "pending_entitlements": [], "catalog_version": catalog.catalog_version}
	else:
		var inventory_payload: Variant = cosmetics.get("inventory", {})
		if not inventory_payload is Dictionary:
			cosmetics["inventory"] = {"schema_version": 1, "entitlements": entitlements}
		elif entitlements.size() > 0:
			cosmetics["inventory"]["entitlements"] = entitlements
		cosmetics["schema_version"] = 1
		cosmetics["catalog_version"] = catalog.catalog_version
	if economy.get("schema_version") != 1:
		economy["schema_version"] = 1
	inventory = CosmeticInventory.new(cosmetics.get("inventory", {}))
	loadout = CosmeticLoadout.new(cosmetics.get("equipped_loadout", DEFAULT_LOADOUT))
	loadout.validate(inventory, catalog)
	cosmetics["inventory"] = inventory.export_data()
	cosmetics["equipped_loadout"] = loadout.to_dictionary()
	if SaveService.store.is_writable():
		var error: Error = SaveService.store.commit_cosmetic_state(cosmetics, economy)
		if error != OK:
			push_warning("Cosmetic state was not saved: %s" % error_string(error))
	ProgressionService.changed.connect(_on_progression_changed)
	_apply_theme()


func wallet_balance() -> int:
	return CurrencyLedger.new(economy.get("ledger", {}) as Dictionary).balance()


func earn(event_id: String, amount: int, source_type: String, repeatable: bool = false) -> bool:
	if amount <= 0 or event_id.is_empty() or economy.is_empty():
		return false
	var working: Dictionary = economy.duplicate(true)
	var ledger_value: Variant = working.get("ledger", {})
	var ledger := CurrencyLedger.new(ledger_value if ledger_value is Dictionary else {})
	var now: int = maxi(1, int(Time.get_unix_time_from_system()))
	var utc: Dictionary = Time.get_datetime_dict_from_unix_time(now)
	var utc_day: String = "%04d-%02d-%02d" % [utc["year"], utc["month"], utc["day"]]
	var stable_id: String = "earn:" + event_id.replace(" ", "_")
	if stable_id.length() > 180:
		stable_id = stable_id.substr(0, 145) + ":" + event_id.sha256_text().substr(0, 32)
	var transaction: Dictionary = {"transaction_id": stable_id, "player_id": "local-profile", "currency_code": "SC",
		"transaction_type": "EARN", "amount": amount, "source_type": source_type, "source_id": event_id,
		"created_at": now, "schema_version": 1, "synchronization_status": "LOCAL_ONLY"}
	if repeatable:
		transaction["repeatable"] = true
		transaction["utc_day"] = utc_day
	if not ledger.apply(transaction):
		return false
	working["schema_version"] = 1
	working["ledger"] = ledger.export_data()
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	if cosmetics.is_empty():
		cosmetics = {"schema_version": 1, "inventory": inventory.export_data(),
			"equipped_loadout": loadout.to_dictionary(), "pending_entitlements": [], "catalog_version": catalog.catalog_version}
	if SaveService.store.commit_cosmetic_state(cosmetics, working) != OK:
		return false
	economy = working
	changed.emit()
	return true


func grant_monetization_reward(transaction: Dictionary) -> bool:
	if not OnlineService.player.is_empty():
		return false
	var request_id: Variant = transaction.get("request_id")
	var transaction_id: Variant = transaction.get("reward_transaction_id")
	var profile_id: Variant = transaction.get("local_profile_id")
	var reward_type: Variant = transaction.get("reward_type")
	var amount: Variant = transaction.get("reward_amount")
	if not request_id is String or not transaction_id is String or transaction_id != "reward:" + request_id \
			or profile_id != "local-profile" or not reward_type is String or not amount is int or amount <= 0 or amount > 100:
		return false
	if reward_type not in ["daily_bonus", "shop_bonus"]:
		return false
	var economy_payload: Dictionary = economy.duplicate(true)
	var raw_ledger: Variant = economy_payload.get("ledger", {})
	var ledger := CurrencyLedger.new(raw_ledger if raw_ledger is Dictionary else {})
	var digests: Dictionary = ledger.export_data().get("transaction_digests", {})
	var day: Variant = transaction.get("utc_day")
	if not day is String or day.length() != 10:
		return false
	var currency_transaction: Dictionary = {
		"transaction_id": transaction_id,
		"player_id": "local-profile",
		"currency_code": "SC",
		"transaction_type": "EARN",
		"amount": amount,
		"source_type": "rewarded_ad_" + reward_type,
		"source_id": request_id,
		"created_at": maxi(1, int(Time.get_unix_time_from_system())),
		"schema_version": 1,
		"synchronization_status": "LOCAL_ONLY",
	}
	if digests.has(transaction_id):
		if not _reward_transaction_matches(ledger.export_data(), currency_transaction):
			return false
	else:
		if not ledger.apply(currency_transaction):
			return false
	economy_payload["schema_version"] = 1
	economy_payload["ledger"] = ledger.export_data()
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	if cosmetics.is_empty():
		cosmetics = {"schema_version": 1, "inventory": inventory.export_data(),
			"equipped_loadout": loadout.to_dictionary(), "catalog_version": catalog.catalog_version}
	var monetization: Dictionary = SaveService.store.monetization_payload()
	if monetization.is_empty():
		monetization = {"schema_version": 1, "reward_transactions": {"schema_version": 1, "transactions": []}}
	var reward_data: Variant = monetization.get("reward_transactions", {})
	if reward_data is Dictionary:
		var rows: Variant = reward_data.get("transactions", [])
		if rows is Array:
			for row: Variant in rows:
				if row is Dictionary and row.get("request_id") == request_id:
					row["state"] = "GRANTED"
					row["grant_status"] = "GRANTED"
	monetization["schema_version"] = 1
	if SaveService.store.commit_monetization_state(cosmetics, economy_payload, monetization) != OK:
		return false
	economy = economy_payload
	changed.emit()
	return true


func persist_reward_transactions(payload: Dictionary) -> bool:
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	if cosmetics.is_empty() and inventory != null and loadout != null and catalog != null:
		cosmetics = {"schema_version": 1, "inventory": inventory.export_data(),
			"equipped_loadout": loadout.to_dictionary(), "catalog_version": catalog.catalog_version}
	if cosmetics.is_empty():
		return false
	var monetization: Dictionary = SaveService.store.monetization_payload()
	if monetization.is_empty():
		monetization = {"schema_version": 1}
	monetization["schema_version"] = 1
	monetization["reward_transactions"] = payload.duplicate(true)
	return SaveService.store.commit_monetization_state(cosmetics, economy, monetization) == OK


func persist_ad_frequency(payload: Dictionary) -> bool:
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	if cosmetics.is_empty() and inventory != null and loadout != null and catalog != null:
		cosmetics = {"schema_version": 1, "inventory": inventory.export_data(),
			"equipped_loadout": loadout.to_dictionary(), "catalog_version": catalog.catalog_version}
	if cosmetics.is_empty():
		return false
	var monetization: Dictionary = SaveService.store.monetization_payload()
	if monetization.is_empty():
		monetization = {"schema_version": 1}
	monetization["schema_version"] = 1
	monetization["ad_frequency"] = payload.duplicate(true)
	return SaveService.store.commit_monetization_state(cosmetics, economy, monetization) == OK


func persist_purchase_entitlements(payload: Dictionary) -> bool:
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	if cosmetics.is_empty() and inventory != null and loadout != null and catalog != null:
		cosmetics = {"schema_version": 1, "inventory": inventory.export_data(),
			"equipped_loadout": loadout.to_dictionary(), "catalog_version": catalog.catalog_version}
	if cosmetics.is_empty():
		return false
	var monetization: Dictionary = SaveService.store.monetization_payload()
	if monetization.is_empty():
		monetization = {"schema_version": 1}
	monetization["schema_version"] = 1
	monetization["purchase_entitlements"] = payload.duplicate(true)
	return SaveService.store.commit_monetization_state(cosmetics, economy, monetization) == OK


func persist_monetization_section(payload: Dictionary) -> bool:
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	if cosmetics.is_empty() and inventory != null and loadout != null and catalog != null:
		cosmetics = {"schema_version": 1, "inventory": inventory.export_data(),
			"equipped_loadout": loadout.to_dictionary(), "catalog_version": catalog.catalog_version}
	if cosmetics.is_empty():
		return false
	var monetization: Dictionary = payload.duplicate(true)
	monetization["schema_version"] = 1
	return SaveService.store.commit_monetization_state(cosmetics, economy, monetization) == OK


## Idempotent IAP SC credit after MZG/Reflex Rush grant. Never invents client-side store rewards.
func apply_iap_credit(transaction_id: String, amount: int) -> bool:
	if amount <= 0 or transaction_id.is_empty() or economy.is_empty():
		return false
	var working: Dictionary = economy.duplicate(true)
	var ledger := CurrencyLedger.new(working.get("ledger", {}) as Dictionary)
	var applied: bool = ledger.apply({
		"transaction_id": "iap:%s" % transaction_id,
		"player_id": str(OnlineService.player.get("id", "local-profile")),
		"currency_code": "SC",
		"transaction_type": "EARN",
		"amount": amount,
		"source_type": "iap_grant",
		"source_id": transaction_id,
		"created_at": maxi(1, int(Time.get_unix_time_from_system())),
		"schema_version": 1,
		"synchronization_status": "SERVER_CONFIRMED",
	})
	if not applied:
		return true # Already credited.
	working["ledger"] = ledger.export_data()
	if not _commit_state(inventory.export_data() if inventory != null else {}, working):
		return false
	economy = working
	changed.emit()
	return true


## Records a server-confirmed SC spend in the local ledger; the transaction id makes it idempotent.
func apply_server_spend(purchase_id: String, amount: int, offer_id: String) -> bool:
	if amount <= 0 or purchase_id.is_empty() or economy.is_empty():
		return false
	var working: Dictionary = economy.duplicate(true)
	var ledger := CurrencyLedger.new(working.get("ledger", {}) as Dictionary)
	if not ledger.apply({
		"transaction_id": "server-spend:%s" % purchase_id.left(160),
		"player_id": str(OnlineService.player.get("id", "local-profile")),
		"currency_code": "SC",
		"transaction_type": "SPEND",
		"amount": amount,
		"source_type": "server_purchase",
		"source_id": offer_id.left(180),
		"created_at": maxi(1, int(Time.get_unix_time_from_system())),
		"schema_version": 1,
		"synchronization_status": "SERVER_CONFIRMED",
	}):
		return false
	working["ledger"] = ledger.export_data()
	return _commit_state(inventory.export_data() if inventory != null else {}, working)


func reconcile_server_wallet(server_balance: int, snapshot_id: String = "") -> void:
	if server_balance < 0:
		return
	var local: int = wallet_balance()
	if server_balance <= local:
		return
	var credit_id: String = snapshot_id if not snapshot_id.is_empty() else "wallet-sync-%d-%d" % [server_balance, local]
	apply_iap_credit(credit_id, server_balance - local)


func _reward_transaction_matches(ledger_data: Dictionary, expected: Dictionary) -> bool:
	for field: String in ["transaction_id", "player_id", "currency_code", "transaction_type", "amount", "source_type", "source_id"]:
		var expected_value: Variant = expected.get(field)
		for collection_name: String in ["transactions", "archived_transactions"]:
			var rows: Variant = ledger_data.get(collection_name, [])
			if not rows is Array:
				continue
			for row: Variant in rows:
				if row is Dictionary and row.get("transaction_id") == expected.get("transaction_id"):
					if row.get(field) != expected_value:
						return false
					break
	return true


func owned(cosmetic_id: String) -> bool:
	return inventory != null and inventory.owns(cosmetic_id, catalog)


func background_color() -> Color:
	var definition: ThemeDefinition = _current_theme_definition()
	return definition.background if definition != null else DesignTokens.BACKGROUND


func sound_stream_for(cue: StringName) -> AudioStream:
	if catalog == null or loadout == null:
		return null
	var item: CosmeticDefinition = catalog.get_item(loadout.sound_pack_id)
	if item == null or not ResourceLoader.exists(item.asset_reference):
		return null
	var pack: SoundPackDefinition = load(item.asset_reference) as SoundPackDefinition
	if pack == null:
		return null
	var event_id: String = _sound_event_for(cue)
	return pack.stream_for(event_id) if not event_id.is_empty() else null


func _sound_event_for(cue: StringName) -> String:
	match cue:
		&"ui_click": return "ui_click"
		&"round_ready", &"round_go": return "round_start"
		&"target_hit", &"partial_success", &"round_success": return "correct"
		&"round_failure", &"game_over": return "incorrect"
		&"round_timeout", &"time_warning": return "timeout"
		&"combo_small", &"combo_large": return "combo"
		&"level_up": return "level_up"
		&"new_record": return "new_record"
		_: return ""


func effect_configuration() -> EffectPackDefinition:
	if catalog == null or loadout == null:
		return null
	var item: CosmeticDefinition = catalog.get_item(loadout.effect_pack_id)
	if item == null or not ResourceLoader.exists(item.asset_reference):
		return null
	return load(item.asset_reference) as EffectPackDefinition


func theme_preview(cosmetic_id: String) -> ThemeDefinition:
	var item: CosmeticDefinition = catalog.get_item(cosmetic_id) as CosmeticDefinition if catalog != null else null
	return load(item.asset_reference) as ThemeDefinition if item != null and item.category == CosmeticDefinition.Category.THEME \
		and ResourceLoader.exists(item.asset_reference) else null


func sound_preview(cosmetic_id: String) -> AudioStream:
	return sound_event_stream(cosmetic_id, "round_start")


func sound_event_stream(cosmetic_id: String, event_id: String) -> AudioStream:
	var item: CosmeticDefinition = catalog.get_item(cosmetic_id) as CosmeticDefinition if catalog != null else null
	if item == null or item.category != CosmeticDefinition.Category.SOUND or not ResourceLoader.exists(item.asset_reference):
		return null
	var pack: SoundPackDefinition = load(item.asset_reference) as SoundPackDefinition
	return pack.stream_for(event_id) if pack != null else null


func effect_pack_preview(cosmetic_id: String) -> EffectPackDefinition:
	var item: CosmeticDefinition = catalog.get_item(cosmetic_id) as CosmeticDefinition if catalog != null else null
	if item == null or item.category != CosmeticDefinition.Category.EFFECT or not ResourceLoader.exists(item.asset_reference):
		return null
	return load(item.asset_reference) as EffectPackDefinition


func shape_skin_preview(cosmetic_id: String) -> ShapeSkinDefinition:
	var item: CosmeticDefinition = catalog.get_item(cosmetic_id) as CosmeticDefinition if catalog != null else null
	if item == null or item.category != CosmeticDefinition.Category.SHAPE or not ResourceLoader.exists(item.asset_reference):
		return null
	return load(item.asset_reference) as ShapeSkinDefinition


func shape_configuration(game_id: StringName) -> ShapeSkinDefinition:
	if catalog == null or loadout == null:
		return null
	var item: CosmeticDefinition = catalog.get_item(loadout.shape_pack_id)
	var skin: ShapeSkinDefinition = load(item.asset_reference) as ShapeSkinDefinition if item != null else null
	if skin == null or not skin.supports(game_id):
		var fallback: CosmeticDefinition = catalog.get_item("shape_classic")
		return load(fallback.asset_reference) as ShapeSkinDefinition if fallback != null else null
	return skin


func purchase(offer_id: String) -> Dictionary:
	if catalog == null or inventory == null:
		return {"status": EconomyService.RESULT_TRANSACTION_FAILED}
	if not OnlineService.player.is_empty():
		return await purchase_online(offer_id)
	var key: String = "local-%s-%s" % [offer_id, str(Time.get_ticks_usec())]
	var result: Dictionary = _service.purchase(offer_id, key, catalog, {"schema_version": 1, "entitlements": inventory.entitlements()},
		economy, int(ProgressionService.progression.data["profile"].get("player_level", 1)),
		_unlocked_achievement_ids(), maxi(1, int(Time.get_unix_time_from_system())))
	if result.get("status") == EconomyService.RESULT_SUCCESS and not bool(result.get("duplicate", false)):
		if not _commit_state(result["inventory"], result["economy"]):
			result["status"] = EconomyService.RESULT_TRANSACTION_FAILED
	purchase_completed.emit(result)
	return result


## Authoritative online cosmetic purchase; resolves SYNC_REQUIRED via /economy/purchases.
func purchase_online(offer_id: String) -> Dictionary:
	var key: String = "online-%s-%s" % [offer_id, str(Time.get_ticks_usec())]
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/shop/purchases", HTTPClient.METHOD_POST, {
		"offer_id": offer_id,
		"expected_catalog_version": catalog.catalog_version if catalog != null else 1,
		"idempotency_key": key,
	})
	if not reply.ok() or not reply.data is Dictionary:
		var failed := {"status": EconomyService.RESULT_SYNC_REQUIRED if reply.code == "OFFLINE" else EconomyService.RESULT_TRANSACTION_FAILED,
			"price_sc": 0, "wallet_balance": wallet_balance()}
		purchase_completed.emit(failed)
		return failed
	var balance: int = int(reply.data.get("wallet_balance", wallet_balance()))
	var price: int = int(reply.data.get("price_sc", 0))
	# The server already charged; mirror the spend locally once per purchase so the shown SC drops too.
	if not bool(reply.data.get("duplicate", false)) and price > 0:
		var purchase: Variant = reply.data.get("purchase")
		var purchase_id: String = str(purchase.get("id", key)) if purchase is Dictionary else key
		apply_server_spend(purchase_id, mini(price, wallet_balance()), offer_id)
	reconcile_server_wallet(balance)
	var inventory_reply: OnlineHttp.Reply = await OnlineService.call_api("/cosmetics/inventory")
	if inventory_reply.ok() and inventory_reply.data is Dictionary and inventory_reply.data.get("entitlements") is Array:
		var now: int = maxi(1, int(Time.get_unix_time_from_system()))
		for row: Variant in inventory_reply.data["entitlements"]:
			if row is Dictionary and row.get("cosmeticId") is String:
				inventory.grant(str(row["cosmeticId"]), "server_purchase", str(row.get("sourceTransactionId", key)),
					"SERVER_CONFIRMED", catalog.catalog_version if catalog != null else 1, now)
		_commit_state(inventory.export_data(), economy)
	var result := {"status": EconomyService.RESULT_SUCCESS, "price_sc": int(reply.data.get("price_sc", 0)),
		"wallet_balance": wallet_balance(), "duplicate": bool(reply.data.get("duplicate", false))}
	purchase_completed.emit(result)
	return result


## Progression stores unlocks as {achievement_id: unlocked_at}; eligibility checks need the IDs.
func _unlocked_achievement_ids() -> Array:
	var unlocked: Variant = ProgressionService.progression.data.get("unlocked_achievements", {})
	return unlocked.keys() if unlocked is Dictionary else []


func equip(cosmetic_id: String) -> bool:
	if catalog == null or inventory == null or loadout == null or not inventory.owns(cosmetic_id, catalog):
		return false
	var previous_loadout: Dictionary = loadout.to_dictionary()
	if not loadout.equip(cosmetic_id, catalog, inventory):
		return false
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	cosmetics["schema_version"] = 1
	cosmetics["inventory"] = inventory.export_data()
	cosmetics["equipped_loadout"] = loadout.to_dictionary()
	cosmetics["catalog_version"] = catalog.catalog_version
	if SaveService.store.commit_cosmetic_state(cosmetics, economy) != OK:
		loadout = CosmeticLoadout.new(previous_loadout)
		return false
	_apply_theme()
	changed.emit()
	return true


func reset_loadout() -> bool:
	var previous_loadout: Dictionary = loadout.to_dictionary() if loadout != null else DEFAULT_LOADOUT.duplicate(true)
	loadout = CosmeticLoadout.new(DEFAULT_LOADOUT)
	if _save_loadout():
		return true
	loadout = CosmeticLoadout.new(previous_loadout)
	_apply_theme()
	return false


func apply_to_tree(root: Node) -> void:
	if _active_theme == null:
		return
	_apply_recursive(root)


func _save_loadout() -> bool:
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	cosmetics["schema_version"] = 1
	cosmetics["inventory"] = inventory.export_data()
	cosmetics["equipped_loadout"] = loadout.export_data()
	cosmetics["catalog_version"] = catalog.catalog_version
	if SaveService.store.commit_cosmetic_state(cosmetics, economy) != OK:
		return false
	_apply_theme()
	changed.emit()
	return true


func _commit_state(inventory_payload: Dictionary, economy_payload: Dictionary) -> bool:
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	cosmetics["schema_version"] = 1
	cosmetics["inventory"] = inventory_payload
	cosmetics["equipped_loadout"] = loadout.to_dictionary() if loadout != null else DEFAULT_LOADOUT.duplicate(true)
	cosmetics["catalog_version"] = catalog.catalog_version
	if SaveService.store.commit_cosmetic_state(cosmetics, economy_payload) == OK:
		inventory = CosmeticInventory.new(inventory_payload)
		economy = economy_payload.duplicate(true)
		changed.emit()
		return true
	return false


func _on_progression_changed() -> void:
	if catalog == null or inventory == null or loadout == null or economy.is_empty():
		return
	var changed_inventory: bool = false
	var reward_ids: Dictionary = ProgressionService.progression.data.get("cosmetic_entitlements", {})
	for legacy_id: String in reward_ids:
		if inventory.entitlements().has(legacy_id):
			continue
		if inventory.grant(legacy_id, "progression_reward", "progression:" + legacy_id,
				"LOCAL_ONLY", catalog.catalog_version, maxi(1, int(Time.get_unix_time_from_system()))):
			changed_inventory = true
	if not changed_inventory:
		return
	var cosmetics: Dictionary = SaveService.store.cosmetic_payload()
	cosmetics["schema_version"] = 1
	cosmetics["inventory"] = inventory.export_data()
	cosmetics["equipped_loadout"] = loadout.to_dictionary()
	cosmetics["catalog_version"] = catalog.catalog_version
	if SaveService.store.commit_cosmetic_state(cosmetics, economy) == OK:
		changed.emit()


func _apply_theme() -> void:
	if SettingsService.high_contrast or loadout == null or catalog == null:
		_active_theme = null
		return
	var definition: ThemeDefinition = _current_theme_definition()
	if definition == null:
		_active_theme = null
		return
	var base: Theme = load("res://data/theme.tres") as Theme
	_active_theme = base.duplicate(true) as Theme
	for control_type: StringName in [&"Label", &"Button", &"PrimaryButton", &"PanelContainer", &"Panel", &"ProgressBar"]:
		_active_theme.set_color(&"font_color", control_type, definition.text_primary)
		_active_theme.set_color(&"font_hover_color", control_type, definition.primary_accent)
		_active_theme.set_color(&"font_pressed_color", control_type, definition.primary_accent)
		_active_theme.set_color(&"font_focus_color", control_type, definition.focus)
		_active_theme.set_color(&"font_disabled_color", control_type, definition.text_secondary)
		_active_theme.set_color(&"font_outline_color", control_type, definition.border)
	# Primary buttons fill with the accent colour, so their label needs dark ink to stay readable.
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		_active_theme.set_color(state, &"PrimaryButton", Color("#0B1F1A"))
	for type: StringName in [&"Button", &"PrimaryButton", &"PanelContainer", &"Panel", &"ProgressBar"]:
		for style_name: StringName in _active_theme.get_stylebox_list(type):
			var source: StyleBox = _active_theme.get_stylebox(style_name, type)
			if source is StyleBoxFlat:
				var style := source.duplicate() as StyleBoxFlat
				style.bg_color = definition.surface if type != &"PrimaryButton" else definition.primary_accent
				style.border_color = definition.border
				_active_theme.set_stylebox(style_name, type, style)
	var root := get_tree().current_scene
	if root != null:
		_apply_recursive(root)


func _current_theme_definition() -> ThemeDefinition:
	if catalog == null or loadout == null:
		return null
	var item: CosmeticDefinition = catalog.get_item(loadout.theme_id)
	if item == null or not ResourceLoader.exists(item.asset_reference):
		item = catalog.get_item("theme_original")
	return load(item.asset_reference) as ThemeDefinition if item != null else null


func _apply_recursive(node: Node) -> void:
	if node.has_method("refresh_cosmetic_background"):
		node.call("refresh_cosmetic_background")
	if node is Control and not SettingsService.high_contrast:
		(node as Control).theme = _active_theme
	for child: Node in node.get_children():
		_apply_recursive(child)

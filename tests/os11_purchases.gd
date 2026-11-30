extends SceneTree


func _initialize() -> void:
	var service_script: Script = load("res://core/economy/economy_service.gd")
	if service_script == null:
		printerr("OS-11 purchases: economy service is missing")
		quit(1)
		return
	var service: Object = service_script.new()
	var catalog: Resource = load("res://data/cosmetics/catalog.tres")
	var inventory := {"schema_version": 1, "entitlements": {}}
	var ledger := CurrencyLedger.new()
	ledger.apply({"transaction_id": "starter:profile-123", "currency_code": "SC", "transaction_type": "EARN",
		"amount": 5000, "source_type": "initial_profile", "source_id": "profile-123", "created_at": 100,
		"schema_version": 1, "synchronization_status": "LOCAL_ONLY"})
	var economy: Dictionary = {"schema_version": 1, "ledger": ledger.export_data(), "purchase_receipts": {}}
	var checks: Array[bool] = []
	var purchased: Dictionary = service.purchase("theme_cyberpunk", "purchase-key-001", catalog, inventory, economy, 1, [], 200)
	checks.append(purchased.get("status") == "SUCCESS")
	checks.append(purchased.get("price_sc", 0) > 0)
	checks.append(purchased.get("inventory", {}).get("entitlements", {}).has("theme_cyberpunk"))
	var balance_after: int = purchased.get("wallet_balance", -1)
	var repeated: Dictionary = service.purchase("theme_cyberpunk", "purchase-key-001", catalog,
		purchased["inventory"], purchased["economy"], 1, [], 201)
	checks.append(repeated.get("status") == "SUCCESS" and repeated.get("wallet_balance") == balance_after)
	var second_purchase: Dictionary = service.purchase("theme_cyberpunk", "purchase-key-002", catalog,
		purchased["inventory"], purchased["economy"], 1, [], 202)
	checks.append(second_purchase.get("status") == "ALREADY_OWNED")
	var bundle: Dictionary = service.purchase("CYBER_COLLECTION", "bundle-key-001", catalog,
		purchased["inventory"], purchased["economy"], 1, [], 203)
	checks.append(bundle.get("status") == "SUCCESS")
	checks.append(bundle.get("purchased_items", []).size() == 3)
	checks.append(bundle.get("inventory", {}).get("entitlements", {}).has("theme_cyberpunk"))
	var locked: Dictionary = service.purchase("title_precision_master", "locked-key-001", catalog,
		inventory, economy, 1, [], 204)
	checks.append(locked.get("status") == "REQUIREMENT_NOT_MET")
	var empty_economy := {"schema_version": 1, "ledger": {"schema_version": 1, "transactions": [], "transaction_digests": {}},
		"purchase_receipts": {}}
	var insufficient: Dictionary = service.purchase("theme_cyberpunk", "poor-key-001", catalog,
		inventory, empty_economy, 1, [], 205)
	checks.append(insufficient.get("status") == "INSUFFICIENT_FUNDS")
	checks.append(insufficient.get("inventory") == inventory and insufficient.get("economy") == empty_economy)
	for index: int in checks.size():
		if not checks[index]:
			printerr("OS-11 purchase check %d failed" % index)
	print("OS-11 purchases: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)

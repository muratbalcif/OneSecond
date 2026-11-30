extends SceneTree

var _checks: int
var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var path: String = str(OS.get_user_data_dir().path_join("os12-save-test.json"))
	DirAccess.remove_absolute(path)
	var store_script: Script = load("res://services/save_store.gd")
	var store: Object = store_script.new(path)
	_check(store.load_data() == OK, "new profile loads offline")
	_check(store.has_method("commit_monetization_state"), "save store exposes atomic monetization commit")
	if store.has_method("commit_monetization_state"):
		var cosmetics := {"schema_version": 1, "inventory": {"entitlements": {"frame_a": true}}}
		var economy := {"schema_version": 1, "ledger": {"transactions": []}}
		var monetization := {"schema_version": 1, "consent": {"state": "UNKNOWN"}, "reward_transactions": {"schema_version": 1, "transactions": []}}
		_check(store.commit_monetization_state(cosmetics, economy, monetization) == OK, "monetization state commits offline")
		var reopened: Object = store_script.new(path)
		_check(reopened.load_data() == OK, "versioned save reloads")
		_check(reopened.monetization_payload().get("schema_version") == 1, "monetization section survives restart")
		_check(reopened.cosmetic_payload().get("inventory", {}).get("entitlements", {}).has("frame_a"), "cosmetic state remains intact")
		_check(reopened.economy_payload().get("schema_version") == 1, "OS-11 SC ledger section remains intact")
	_check(store.has_method("monetization_payload"), "save store reads monetization section")
	DirAccess.remove_absolute(path)
	print("OS-12 offline save: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)

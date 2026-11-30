class_name AdRequestContext
extends Resource

@export var request_id: String = ""
@export var placement_id: String = ""
@export var local_profile_id: String = ""
@export var source_run_id: String = ""
@export var game_mode: String = ""
@export var created_at_utc: int = 0
@export var foreground: bool = false
@export var round_active: bool = false
@export var purchase_active: bool = false
@export var owns_remove_ads: bool = false
@export var consent_permits_ads: bool = false
@export var ad_ready: bool = false
@export var fullscreen_active: bool = false
@export var result_presented: bool = false
@export var natural_game_over: bool = false
@export var abandoned: bool = false
@export var technical_error: bool = false


static func create(placement: String, profile: String, run_id: String = "", mode: String = "") -> AdRequestContext:
	var context := AdRequestContext.new()
	context.request_id = "ad_%s_%s" % [str(Time.get_ticks_usec()), Crypto.new().generate_random_bytes(8).hex_encode()]
	context.placement_id = placement
	context.local_profile_id = profile
	context.source_run_id = run_id
	context.game_mode = mode
	context.created_at_utc = int(Time.get_unix_time_from_system())
	return context

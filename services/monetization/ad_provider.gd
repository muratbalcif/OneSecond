class_name AdProvider
extends RefCounted

signal initialization_completed
signal initialization_failed(error_code: String)
signal ad_event(result: AdResult)

var _initialized: bool


func initialize(_config: Resource) -> void:
	push_error("AdProvider.initialize must be implemented by a provider")


func is_initialized() -> bool:
	return _initialized


## True while a full-screen ad owns the screen (Godot is backgrounded during that time).
func is_presenting() -> bool:
	return false


func load_rewarded(_placement_id: String) -> void:
	push_error("AdProvider.load_rewarded must be implemented by a provider")


func is_rewarded_ready(_placement_id: String) -> bool:
	return false


func show_rewarded(_placement_id: String, _request_id: String) -> void:
	push_error("AdProvider.show_rewarded must be implemented by a provider")


func load_interstitial(_placement_id: String) -> void:
	push_error("AdProvider.load_interstitial must be implemented by a provider")


func is_interstitial_ready(_placement_id: String) -> bool:
	return false


func show_interstitial(_placement_id: String, _request_id: String) -> void:
	push_error("AdProvider.show_interstitial must be implemented by a provider")


func load_banner(_placement_id: String) -> void:
	push_error("AdProvider.load_banner must be implemented by a provider")


func show_banner(_placement_id: String) -> void:
	push_error("AdProvider.show_banner must be implemented by a provider")


func hide_banner() -> void:
	push_error("AdProvider.hide_banner must be implemented by a provider")


func destroy_banner() -> void:
	push_error("AdProvider.destroy_banner must be implemented by a provider")


func set_privacy_configuration(_configuration: Dictionary) -> void:
	push_error("AdProvider.set_privacy_configuration must be implemented by a provider")


func dispose() -> void:
	_initialized = false

class_name BannerController
extends RefCounted

## Owns at most one adaptive banner: reserved layout height, no duplicates, collapse on failure.

signal reservation_changed(height: int)
signal visibility_changed(visible: bool)

const PLACEMENT: String = "banner_menu"

var _provider: AdProvider
var _config: AdConfig
var _placement: AdPlacementPolicy
var _entitlements: AdEntitlementPolicy
var _entitlement_source: EntitlementService
var _consent: Callable
var _profile: Callable
var _active_scene: String = ""
var _active_page: StringName = &""
var _reserved_height: int = 0
var _visible: bool = false
var _load_failed: bool = false
var _listening: bool = false


func _init(provider: AdProvider, config: AdConfig, placement: AdPlacementPolicy,
		entitlements: AdEntitlementPolicy, entitlement_source: EntitlementService,
		consent_ok: Callable, profile_id: Callable) -> void:
	_provider = provider
	_config = config
	_placement = placement
	_entitlements = entitlements
	_entitlement_source = entitlement_source
	_consent = consent_ok
	_profile = profile_id
	if _provider != null:
		_provider.ad_event.connect(_on_ad_event)
		_listening = true


func reserved_height() -> int:
	return _reserved_height


func is_visible() -> bool:
	return _visible


func sync_screen(scene_path: String, page: StringName = &"") -> void:
	_active_scene = scene_path
	_active_page = page
	_load_failed = false
	_refresh()


func hide_banner() -> void:
	_destroy()


func on_foreground(active: bool) -> void:
	if not active:
		_hide_native()
		return
	_refresh()


func on_entitlements_changed() -> void:
	_load_failed = false
	_refresh()


func dispose() -> void:
	if _listening and _provider != null and _provider.ad_event.is_connected(_on_ad_event):
		_provider.ad_event.disconnect(_on_ad_event)
	_listening = false
	_destroy()
	_provider = null
	_config = null
	_placement = null
	_entitlements = null
	_entitlement_source = null
	_consent = Callable()
	_profile = Callable()


func _refresh() -> void:
	if not _can_show():
		_destroy()
		return
	# Reserve before load so layout does not jump when the creative arrives.
	_set_reserved(_banner_height())
	if _provider == null:
		return
	_provider.load_banner(PLACEMENT)


func _can_show() -> bool:
	if _provider == null or not _provider.is_initialized() or _config == null \
			or not _config.ads_enabled or not _config.banner_enabled:
		return false
	if _load_failed:
		return false
	if _consent.is_valid() and not bool(_consent.call()):
		return false
	var profile: String = str(_profile.call()) if _profile.is_valid() else ""
	if _entitlements != null and _entitlements.owns_remove_ads(_entitlement_source, profile):
		return false
	return _placement != null and _placement.allows_banner(_active_scene, _active_page)


## Reserved layout height in viewport units: the native adaptive height (+ nav-bar inset) when the bridge reports
## it, otherwise the configured fallback.
func _banner_height() -> int:
	var fallback: int = maxi(1, int(_config.get("banner_reserved_height")) if _config != null else 100)
	var native_px: int = _provider.banner_height_px() if _provider != null else 0
	var window_height: int = DisplayServer.window_get_size().y
	var tree := Engine.get_main_loop() as SceneTree
	if native_px <= 0 or window_height <= 0 or tree == null:
		return fallback
	return maxi(fallback, ceili(float(native_px) * tree.root.get_visible_rect().size.y / float(window_height)))


func _set_reserved(height: int) -> void:
	if _reserved_height == height:
		return
	_reserved_height = height
	reservation_changed.emit(_reserved_height)


func _show_native() -> void:
	if _provider == null or _visible:
		return
	_provider.show_banner(PLACEMENT)
	_visible = true
	visibility_changed.emit(true)


func _hide_native() -> void:
	if _provider == null:
		_visible = false
		return
	_provider.hide_banner()
	if _visible:
		_visible = false
		visibility_changed.emit(false)


func _destroy(clear_failure: bool = true) -> void:
	_hide_native()
	if _provider != null:
		_provider.destroy_banner()
	if clear_failure:
		_load_failed = false
	_set_reserved(0)


func _on_ad_event(result: AdResult) -> void:
	if result == null or result.format != AdFormat.Value.BANNER:
		return
	match result.event_type:
		&"AD_LOADED":
			_load_failed = false
			if _can_show():
				_set_reserved(_banner_height())
				_show_native()
			else:
				_destroy()
		&"AD_LOAD_FAILED", &"AD_SHOW_FAILED":
			_load_failed = true
			_destroy(false)

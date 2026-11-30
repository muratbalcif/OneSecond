class_name ConsentService
extends RefCounted

signal changed
signal privacy_options_opened

enum Status { UNKNOWN, REQUIRED, OBTAINED, NOT_REQUIRED, DENIED, UNAVAILABLE }

var status: Status = Status.UNKNOWN
var privacy_options_required: bool
var audience_classification: String = "unknown"
var audience_classification_confirmed: bool
var child_privacy_signals_configured: bool
var att_authorization: String = "NOT_APPLICABLE"
var _refresh_complete: bool
var _provider: Object


func _init(provider: Object = null) -> void:
	_provider = provider


func refresh() -> void:
	_refresh_complete = false
	if _provider == null or not _provider.has_method("request_consent_info_update"):
		status = Status.UNAVAILABLE
		changed.emit()
		return
	_provider.request_consent_info_update()


func apply_refresh(raw_status: String, can_request_ads: bool, options_required: bool) -> void:
	_refresh_complete = raw_status in ["OBTAINED", "NOT_REQUIRED", "DENIED"]
	privacy_options_required = options_required
	match raw_status:
		"OBTAINED": status = Status.OBTAINED if can_request_ads else Status.DENIED
		"NOT_REQUIRED": status = Status.NOT_REQUIRED if can_request_ads else Status.DENIED
		"REQUIRED": status = Status.REQUIRED
		"DENIED": status = Status.DENIED
		_: status = Status.UNAVAILABLE
	changed.emit()


func set_audience_classification(kind: String, confirmed: bool, child_signals_configured: bool) -> void:
	audience_classification = kind if kind in ["adult", "child", "mixed", "unknown"] else "unknown"
	audience_classification_confirmed = confirmed
	child_privacy_signals_configured = child_signals_configured
	changed.emit()


func set_att_authorization(value: String) -> void:
	att_authorization = value if value in ["NOT_APPLICABLE", "NOT_DETERMINED", "RESTRICTED", "DENIED", "AUTHORIZED"] else "NOT_DETERMINED"
	changed.emit()


func ads_may_be_requested() -> bool:
	if not _refresh_complete or not audience_classification_confirmed:
		return false
	if audience_classification in ["child", "mixed"] and not child_privacy_signals_configured:
		return false
	return status in [Status.OBTAINED, Status.NOT_REQUIRED]


func show_privacy_options() -> bool:
	if not privacy_options_required or _provider == null or not _provider.has_method("show_privacy_options"):
		return false
	_provider.show_privacy_options()
	privacy_options_opened.emit()
	return true


func privacy_options_available() -> bool:
	return privacy_options_required and _provider != null and _provider.has_method("show_privacy_options")

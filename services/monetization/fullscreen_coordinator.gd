class_name FullscreenCoordinator
extends RefCounted

signal presentation_started(kind: String, request_id: String)
signal presentation_finished(kind: String, request_id: String)

var active_kind: String = ""
var active_request_id: String = ""


func is_active() -> bool:
	return not active_request_id.is_empty()


func begin(kind: String, request_id: String, foreground: bool, safe_scene: bool, round_active: bool, purchase_active: bool) -> bool:
	if is_active() or kind not in ["rewarded", "interstitial", "purchase", "consent"] or request_id.is_empty():
		return false
	if not foreground or not safe_scene or round_active or purchase_active and kind != "purchase":
		return false
	if kind == "purchase" and purchase_active:
		return false
	active_kind = kind
	active_request_id = request_id
	presentation_started.emit(active_kind, active_request_id)
	return true


func finish(request_id: String) -> bool:
	if not is_active() or request_id != active_request_id:
		return false
	var completed_kind: String = active_kind
	var completed_id: String = active_request_id
	active_kind = ""
	active_request_id = ""
	presentation_finished.emit(completed_kind, completed_id)
	return true


func cancel_active() -> bool:
	return finish(active_request_id)

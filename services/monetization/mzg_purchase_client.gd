class_name MzgPurchaseClient
extends RefCounted

## Talks to MZG Studio purchase verification API with the player's Firebase ID token.

const APPLICATION_ID: String = "app_onesecond"
const DEFAULT_BASE: String = "https://api.mzgstudio.com"

var _http: OnlineHttp
var _base: String


func _init(http: OnlineHttp, base_url: String = "") -> void:
	_http = http
	_base = base_url.trim_suffix("/")
	if _base.is_empty():
		_base = DEFAULT_BASE


func verify(id_token: String, platform: String, product_id: String, purchase_token: String) -> OnlineHttp.Reply:
	return await _send("/api/v1/purchases/verify", HTTPClient.METHOD_POST, id_token, {
		"applicationId": APPLICATION_ID,
		"platform": platform,
		"productId": product_id,
		"purchaseToken": purchase_token,
	})


func transaction(id_token: String, transaction_id: String) -> OnlineHttp.Reply:
	return await _send("/api/v1/purchases/transactions/%s" % transaction_id, HTTPClient.METHOD_GET, id_token, {})


func entitlements(id_token: String) -> OnlineHttp.Reply:
	return await _send("/api/v1/purchases/entitlements?applicationId=%s" % APPLICATION_ID, HTTPClient.METHOD_GET, id_token, {})


func restore(id_token: String) -> OnlineHttp.Reply:
	return await _send("/api/v1/purchases/restore", HTTPClient.METHOD_POST, id_token, {
		"applicationId": APPLICATION_ID,
	})


func _send(path: String, method: HTTPClient.Method, id_token: String, payload: Dictionary) -> OnlineHttp.Reply:
	var rejected := OnlineHttp.Reply.new()
	if _http == null or _base.is_empty() or id_token.is_empty():
		rejected.code = "AUTH_REQUIRED"
		return rejected
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + id_token,
		"Accept: application/json",
	])
	var body: String = JSON.stringify(payload) if method != HTTPClient.METHOD_GET else ""
	return await _http.send(_base + path, method, headers, body, true)

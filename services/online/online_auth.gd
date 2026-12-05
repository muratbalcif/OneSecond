class_name OnlineAuth
extends Node

signal refresh_finished

const IDENTITY_URL: String = "https://identitytoolkit.googleapis.com/v1/accounts:"
const TOKEN_URL: String = "https://securetoken.googleapis.com/v1/token"
var storage: OnlineSecureStorage = OnlineSecureStorage.new()
var identity: NativeOnlineIdentity = NativeOnlineIdentity.new()
var api_key: String
var uid: String
var id_token: String
var error_code: String
var _refresh_token: String
var _valid_until_usec: int
var _generation: int
var _refreshing: bool
var _http: OnlineHttp


func _ready() -> void:
	_http = OnlineHttp.new()
	add_child(_http)


func anonymous() -> bool:
	if api_key.is_empty():
		error_code = "AUTH_CONFIG_MISSING"
		return false
	if not _refresh_token.is_empty():
		return not (await token()).is_empty()
	var restored: String = storage.read_refresh_token()
	if not restored.is_empty():
		_refresh_token = restored
		return not (await token()).is_empty()
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await _firebase("signUp", {"returnSecureToken": true})
	return _take(reply, generation)


## A session from an earlier launch exists (refresh token in memory or on disk). Restoring it never signs up
## a new anonymous player; only sign_out() or clearing app data removes it.
func has_stored_session() -> bool:
	return not _refresh_token.is_empty() or not storage.read_refresh_token().is_empty()


func sign_in_with_custom_token(custom_token: String) -> bool:
	if api_key.is_empty():
		error_code = "AUTH_CONFIG_MISSING"
		return false
	if custom_token.is_empty():
		error_code = "INVALID_TOKEN"
		return false
	var generation: int = _generation
	# Custom token is exchanged for a normal Firebase ID token + refresh token.
	var reply: OnlineHttp.Reply = await _firebase("signInWithCustomToken", {
		"token": custom_token,
		"returnSecureToken": true,
	})
	# Allow switching accounts when exchanging a custom token.
	var previous_uid: String = uid
	uid = ""
	var accepted: bool = _take(reply, generation)
	if not accepted and not previous_uid.is_empty():
		uid = previous_uid
	return accepted


func token(force: bool = false) -> String:
	if not force and Time.get_ticks_usec() < _valid_until_usec:
		return id_token
	if _refreshing:
		await refresh_finished
		return id_token if Time.get_ticks_usec() < _valid_until_usec else ""
	if _refresh_token.is_empty() or api_key.is_empty():
		return ""
	_refreshing = true
	var generation: int = _generation
	var form: String = "grant_type=refresh_token&refresh_token=" + _refresh_token.uri_encode()
	var reply: OnlineHttp.Reply = await _http.send(TOKEN_URL + "?key=" + api_key.uri_encode(),
		HTTPClient.METHOD_POST, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), form)
	var accepted: bool = _take(reply, generation)
	_refreshing = false
	refresh_finished.emit()
	return id_token if accepted else ""


func link(provider: String) -> bool:
	if provider not in ["google.com", "apple.com"] or not identity.supported(provider):
		error_code = "NATIVE_PROVIDER_UNAVAILABLE"
		return false
	var generation: int = _generation
	var previous_uid: String = uid
	var credential: Dictionary = await identity.request_credential(provider)
	if credential.is_empty() or generation != _generation:
		return false
	var current: String = await token()
	if current.is_empty() or generation != _generation:
		return false
	var post_body: String = "providerId=" + provider.uri_encode()
	for key: String in ["id_token", "access_token", "nonce"]:
		if credential.get(key) is String:
			post_body += "&%s=%s" % [key, String(credential[key]).uri_encode()]
	var reply: OnlineHttp.Reply = await _firebase("signInWithIdp", {
		"idToken": current, "requestUri": "http://localhost", "postBody": post_body,
		"returnSecureToken": true, "returnIdpCredential": true,
	})
	if generation != _generation:
		return false
	if (reply.ok() and reply.data is Dictionary and (reply.data.get("needConfirmation", false)
			or reply.data.get("localId") != previous_uid)) or reply.code in [
			"FEDERATED_USER_ID_ALREADY_LINKED", "EMAIL_EXISTS", "CREDENTIAL_ALREADY_IN_USE"]:
		error_code = "ACCOUNT_CONFLICT"
		return false
	return _take(reply, generation)


func sign_out() -> void:
	_generation += 1
	id_token = ""
	uid = ""
	error_code = ""
	_refresh_token = ""
	_valid_until_usec = 0
	storage.clear_refresh_token()


func _take(reply: OnlineHttp.Reply, generation: int) -> bool:
	if generation != _generation:
		return false
	if not reply.ok() or not reply.data is Dictionary:
		error_code = reply.code
		return false
	var result: Dictionary = reply.data
	var next_id: String = str(result.get("localId", result.get("user_id", "")))
	var next_token: String = str(result.get("idToken", result.get("id_token", "")))
	if next_id.is_empty():
		# signInWithCustomToken returns no localId; the uid is in the ID token itself.
		next_id = uid_from_id_token(next_token)
	var next_refresh: String = str(result.get("refreshToken", result.get("refresh_token", "")))
	var expiry: int = str(result.get("expiresIn", result.get("expires_in", "0"))).to_int()
	if next_id.is_empty() or next_token.is_empty() or next_refresh.is_empty() or expiry < 30:
		error_code = "INVALID_RESPONSE"
		return false
	if not uid.is_empty() and next_id != uid:
		error_code = "ACCOUNT_CONFLICT"
		return false
	id_token = next_token
	uid = next_id
	_refresh_token = next_refresh
	_valid_until_usec = Time.get_ticks_usec() + (mini(expiry, 3600) - 20) * 1000000
	storage.write_refresh_token(_refresh_token)
	error_code = ""
	return true


## Reads `user_id` (or `sub`) from a Firebase ID token payload. Signature is the server's job; this is only for local binding.
static func uid_from_id_token(id_token_value: String) -> String:
	var parts: PackedStringArray = id_token_value.split(".")
	if parts.size() != 3:
		return ""
	var payload: String = parts[1].replace("-", "+").replace("_", "/")
	while payload.length() % 4 != 0:
		payload += "="
	var claims: Variant = JSON.parse_string(Marshalls.base64_to_utf8(payload))
	if not claims is Dictionary:
		return ""
	return str((claims as Dictionary).get("user_id", (claims as Dictionary).get("sub", "")))


func _firebase(action: String, payload: Dictionary) -> OnlineHttp.Reply:
	return await _http.send(IDENTITY_URL + action + "?key=" + api_key.uri_encode(),
		HTTPClient.METHOD_POST, PackedStringArray(["Content-Type: application/json"]), JSON.stringify(payload))

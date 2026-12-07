class_name OnlineHttp
extends Node

const MAX_RESPONSE_BYTES: int = 524288
const TIMEOUT_SECONDS: float = 8.0
const RETRYABLE_STATUS: Array[int] = [502, 503, 504]


class Reply:
	var status: int = 0
	var data: Variant
	var code: String = "NETWORK_ERROR"

	func ok() -> bool:
		return status >= 200 and status < 300 and code.is_empty()


func send(url: String, method: HTTPClient.Method, headers: PackedStringArray = [],
		body: String = "", retry_safe: bool = false) -> Reply:
	var reply: Reply = await _once(url, method, headers, body)
	if retry_safe and (reply.status == 0 or reply.status in RETRYABLE_STATUS) and is_inside_tree():
		await get_tree().create_timer(0.35).timeout
		return await _once(url, method, headers, body)
	return reply


func _once(url: String, method: HTTPClient.Method, headers: PackedStringArray, body: String) -> Reply:
	var reply := Reply.new()
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	request.body_size_limit = MAX_RESPONSE_BYTES
	request.max_redirects = 0
	add_child(request)
	var error: Error = request.request(url, headers, method, body)
	if error != OK:
		request.queue_free()
		return reply
	var response: Array = await request.request_completed
	request.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return reply
	reply.status = int(response[1])
	var bytes: PackedByteArray = response[3]
	var decoded: Variant = {}
	if not bytes.is_empty():
		var parser := JSON.new()
		decoded = parser.data if parser.parse(bytes.get_string_from_utf8()) == OK else null
	reply.data = decoded
	if reply.status >= 200 and reply.status < 300:
		reply.code = "" if decoded is Dictionary or decoded is Array else "INVALID_RESPONSE"
	elif decoded is Dictionary and decoded.get("error") is Dictionary:
		var failure: Dictionary = decoded["error"]
		reply.code = str(failure.get("code", failure.get("message", "REQUEST_FAILED")))
	else:
		reply.code = "REQUEST_FAILED"
	return reply

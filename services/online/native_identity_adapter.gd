class_name NativeOnlineIdentity
extends RefCounted


func supported(_provider: String) -> bool:
	return false


func request_credential(_provider: String) -> Dictionary:
	return {}

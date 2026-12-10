extends Node
## OS-50 Google Play Games sign-in (Android only). Play signs players in automatically at launch;
## Settings offers a manual sign-in when that did not happen. Independent of the game's own account.

signal changed

const SINGLETON: String = "OneSecondPlayGames"

var signed_in: bool
var display_name: String
var _plugin: Object


func _ready() -> void:
	if not Engine.has_singleton(SINGLETON):
		return
	_plugin = Engine.get_singleton(SINGLETON)
	_plugin.connect("sign_in_result", _on_sign_in_result)
	_plugin.call("checkSignIn")


func available() -> bool:
	return _plugin != null


func sign_in() -> void:
	if _plugin != null:
		_plugin.call("signIn")


func _on_sign_in_result(ok: bool, player_name: String) -> void:
	signed_in = ok
	display_name = player_name
	changed.emit()

extends SceneTree

## OS-25 share + deep-link parse/navigation safety (no auto friend accept / purchase).

var _failed := 0


func _init() -> void:
	var share: Node = load("res://services/share_service.gd").new()
	_check(share.parse_deep_link("").is_empty(), "empty link rejected")
	_check(share.parse_deep_link("https://evil.example/app/reflex-rush/friend/OS-ABCDEF").is_empty(),
		"foreign host rejected")
	var friend: Dictionary = share.parse_deep_link("https://mzgstudio.com/app/reflex-rush/friend/OS-ABCDEF")
	_check(friend.get("type") == "friend" and friend.get("code") == "OS-ABCDEF", "friend code parsed")
	_check(share.parse_deep_link("https://mzgstudio.com/app/reflex-rush/friend/../../../etc").is_empty(),
		"path traversal friend rejected")
	var duel: Dictionary = share.parse_deep_link(
		"reflexrush://duel/11111111-2222-3333-4444-555555555555")
	_check(duel.get("type") == "duel", "scheme duel parsed")
	_check(share.parse_deep_link("https://mzgstudio.com/app/reflex-rush/duel/not-a-uuid").is_empty(),
		"invalid duel uuid rejected")
	_check(share.invite_url("OS-ABCDEF").contains("/friend/OS-ABCDEF"), "invite url embeds code")
	_check(share._safe_code("OS-ABCDEF"), "friend code validator accepts OS-XXXXXX")
	_check(not share._safe_code("OS-ABC"), "short friend code rejected")
	share.free()
	if _failed == 0:
		print("os25_share_deeplink: PASS")
		quit(0)
	else:
		print("os25_share_deeplink: FAIL (%d)" % _failed)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok — ", label)
	else:
		_failed += 1
		print("  FAIL — ", label)

class_name ShopServices
extends RefCounted

## Resolve autoloads by path so preview scripts compile under `godot --script` tests.


static func cosmetics() -> Node:
	return _root().get_node_or_null("CosmeticService")


static func monetization() -> Node:
	return _root().get_node_or_null("MonetizationService")


static func audio() -> Node:
	return _root().get_node_or_null("AudioService")


static func online() -> Node:
	return _root().get_node_or_null("OnlineService")


static func _root() -> Window:
	return Engine.get_main_loop().root as Window

class_name MemoryPreviewController
extends RefCounted

var showing_choices: bool = false
var reference: Label


func begin() -> void:
	if not showing_choices:
		reference.show()


func activate() -> void:
	reference.hide()
	showing_choices = true

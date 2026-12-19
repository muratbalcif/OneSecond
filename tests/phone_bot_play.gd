extends Node

## Clip plans and titles, then the bot plays real runs on the real clock: every classic game it can meet, then a duel.
## Uses its own profile, like the bot on the phone.

func _ready() -> void:
	await get_tree().process_frame
	reparent(get_tree().root)
	SaveService.store = SaveStore.new("user://phone_bot_test_profile.json")
	var failures: int = _plan_errors()
	for number: int in [0, 2, 4, 6, 1, 3]:
		var plan: Dictionary = PhoneBotPlan.for_clip(number)
		var play: Node = load("res://bot/phone_bot_play.gd").new()
		add_child(play)
		play.start(plan)
		await play.finished
		# The last classic round is lost on purpose.
		var wanted: int = int(plan.rounds) - 1 if plan.template == "classic" else 10 - int(play.mistakes)
		var ok: bool = play.score == wanted
		failures += 0 if ok else 1
		print("phone_bot play %s clip %d %s: %d of %d" % ["ok" if ok else "FAIL", number, plan.template, play.score, wanted])
		play.queue_free()
		get_tree().current_scene.queue_free()
		get_tree().current_scene = null
		await get_tree().process_frame
	DirAccess.remove_absolute("user://phone_bot_test_profile.json")
	get_tree().quit(1 if failures > 0 else 0)


func _plan_errors() -> int:
	var errors: PackedStringArray = []
	var seeds: Dictionary = {}
	var templates: Dictionary = {}
	for number: int in 40:
		var plan: Dictionary = PhoneBotPlan.for_clip(number)
		seeds[plan.seed] = true
		templates["%s:%s" % [plan.template, plan.locale]] = true
		var details: Dictionary = PhoneBotPlan.metadata(plan, 17)
		if str(plan.seed).length() != 32 or not str(details.title).ends_with("#Shorts") or str(details.title).contains("%") \
				or str(details.title).length() > 100 or not str(details.description).contains("play.google.com") \
				or not str(details.description).contains("apps.apple.com"):
			errors.append("clip %d: %s %s" % [number, plan, details])
	if seeds.size() != 40 or templates.size() != 6:
		errors.append("clips repeat: %d seeds, %s" % [seeds.size(), templates.keys()])
	if PhoneBotPlan.interval_seconds(6) != 14400 or PhoneBotPlan.interval_seconds(0) != 86400 or PhoneBotPlan.interval_seconds(5000) != 864:
		errors.append("interval")
	print("phone_bot plan %s" % ("ok" if errors.is_empty() else "FAIL\n" + "\n".join(errors)))
	return errors.size()

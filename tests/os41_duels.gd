extends RefCounted

## Duels redesign: art loads, signed-out shows one sign-in notice (no fake stats), server-shaped data fills the
## stats and Active / Invitations / History tabs, each empty tab has its own illustrated state and CTA, no
## "Signed in" line, Competition stays selected, EN/TR keys exist and phone/tablet sizes fit.
## The API base points at an unreachable local port so nothing reaches a real server.

const DUELS: String = "res://scenes/duels_dashboard.tscn"
const Capture = preload("res://tests/duels_capture.gd")
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932), Vector2i(768, 1024)]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	var saved_base: String = OnlineService.get("_base")
	var saved_features: Dictionary = OnlineService.features
	var saved_player: Dictionary = OnlineService.player
	var saved_locale: String = TranslationServer.get_locale()
	OnlineService.set("_base", "http://127.0.0.1:9")
	OnlineService.features = Capture.FEATURES.duplicate()
	OnlineService.player = {}
	TranslationServer.set_locale("en")
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)

	var missing: Array[String] = []
	for id: String in ["duels_hero", "du_handshake", "du_users", "du_robot", "du_swords", "du_mail", "du_history"]:
		if not ResourceLoader.exists("res://assets/duels/%s.svg" % id):
			missing.append(id)
	_check.call(missing.is_empty(), "duels hero and icons exist %s" % [missing])

	var signed_out: SafeScreen = await _mount()
	_check.call(signed_out.find_child("NoticeAction", true, false) != null
		and signed_out.find_child("DuelStats", true, false) == null, "signed out: sign-in notice and no stats")
	_check.call(signed_out.find_child("PlayAi", true, false) != null, "signed out still offers Play vs AI")
	_check.call(not (signed_out.find_child("Status", true, false) as Label).visible, "no status line (no 'Signed in')")
	var navigation := signed_out.find_child("BottomNavigation", true, false) as ArcadeBottomNavigation
	_check.call(navigation != null and navigation.active_destination == 1, "Duels keeps Competition selected")
	signed_out.queue_free()
	await _runner.get_tree().process_frame

	OnlineService.player = Capture.PLAYER.duplicate()
	var screen: SafeScreen = await _mount()
	screen.render(Capture.STATS, Capture.items())
	await _runner.get_tree().process_frame
	_check.call(_values(screen) == ["12", "7", "2", "3"], "stats show wins/losses/draws/streak (got %s)" % [_values(screen)])
	_check.call(screen.find_child("FindOpponent", true, false) is Button
		and screen.find_child("FallbackHint", true, false) != null, "Find Opponent CTA with AI fallback hint")
	var ai_pill := screen.find_child("PlayAi", true, false).find_child("PillText", true, false) as Label
	_check.call(ai_pill != null and ai_pill.text == "LB_AI_BADGE", "Play vs AI card is labelled AI")
	_check.call(_cards(screen).size() == 2 and _pills(screen) == ["DU_STATUS_YOUR_TURN", "OS23_WAITING_OPPONENT"],
		"Active tab lists the two active duels %s" % [_pills(screen)])
	(screen.find_child("Tab_1", true, false) as Button).pressed.emit()
	await _runner.get_tree().process_frame
	var invites: Array = _cards(screen)
	_check.call(invites.size() == 2 and _pills(screen) == ["DU_STATUS_INVITED", "DU_STATUS_SENT"]
		and invites[0].find_child("Action_DU_ACCEPT", true, false) != null
		and invites[1].find_child("Action_DU_ACCEPT", true, false) == null,
		"Invitations: incoming first with Accept/Decline, sent invite has no actions")
	(screen.find_child("Tab_2", true, false) as Button).pressed.emit()
	await _runner.get_tree().process_frame
	_check.call(_pills(screen) == ["OS23_VICTORY", "OS23_DEFEAT", "OS23_DRAW"]
		and (_cards(screen)[0].find_child("Score", true, false) as Label).text == "92 – 77",
		"History shows outcomes and real scores %s" % [_pills(screen)])
	screen.render({}, [])
	var empties: Array[String] = []
	for tab: int in 3:
		(screen.find_child("Tab_%d" % tab, true, false) as Button).pressed.emit()
		await _runner.get_tree().process_frame
		var empty: Node = screen.find_child("EmptyState", true, false)
		if empty != null and empty.find_child("EmptyCta", true, false) != null and _cards(screen).is_empty():
			empties.append((empty.find_child("EmptyCta", true, false) as Button).text)
	_check.call(empties == ["DU_FIND_OPPONENT", "DU_CHALLENGE_FRIEND", "DU_FIND_OPPONENT"],
		"each empty tab has an illustrated state with a contextual CTA %s" % [empties])
	_check.call(_values(screen) == ["0", "0", "0", "0"], "empty stats are zeros, not samples")
	screen.queue_free()
	await _runner.get_tree().process_frame

	var result: SafeScreen = await _mount(Capture.RESULT)
	result.render(Capture.result("WIN", "me"))
	_check.call(_row(result, "Correct") == ["10", "7"] and _row(result, "Wrong") == ["0", "2"]
		and _row(result, "Timeouts") == ["0", "1"] and _row(result, "Reaction") == ["636 ms", "812 ms"],
		"duel result compares correct, wrong, timeouts and reaction for both players")
	_check.call((result.find_child("OwnSide", true, false).find_child("Score", true, false) as Label).text == "10"
		and (result.find_child("Outcome", true, false) as Label).text == "OS23_VICTORY", "duel result shows whole scores and the outcome")
	result.render(Capture.forfeit())
	_check.call(_row(result, "Correct") == ["10", "—"] and _row(result, "Wrong") == ["0", "—"],
		"a forfeited opponent shows dashes, not zeros")
	result.render({"state": "EXPIRED", "outcome": null})
	_check.call(result.find_child("OutcomeCard", true, false) == null, "a duel without a result is not shown as a draw")
	result.queue_free()
	await _runner.get_tree().process_frame

	var untranslated: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in ["DU_FIND_OPPONENT", "DU_AI_FALLBACK_HINT", "DU_CHALLENGE_FRIEND", "DU_PLAY_AI",
				"DU_WIN_STREAK", "DU_TAB_ACTIVE", "DU_TAB_INVITES", "DU_TAB_HISTORY", "DU_STATUS_YOUR_TURN",
				"DU_STATUS_INVITED", "DU_STATUS_SENT", "DU_EMPTY_ACTIVE", "DU_EMPTY_INVITES", "DU_EMPTY_HISTORY",
				"DU_ACCEPT", "DU_DECLINE", "DU_STAT_CORRECT", "DU_STAT_WRONG", "DU_STAT_TIMEOUTS"]:
			if tr(key) == key:
				untranslated.append("%s:%s" % [language, key])
	_check.call(untranslated.is_empty(), "duels keys exist in EN and TR %s" % [untranslated])

	var problems: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in SIZES:
			_view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			for scene: String in [DUELS, Capture.RESULT]:
				var page: SafeScreen = await _mount(scene)
				if scene == DUELS:
					page.render(Capture.STATS, Capture.items())
				else:
					page.render(Capture.result("WIN", "me"))
				for frame: int in range(2):
					await _runner.get_tree().process_frame
				var spill: Array[String] = []
				_overflow(page, float(_view.size.x), spill)
				var scroll := page.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
				var nav := page.find_child("BottomNavigation", true, false) as Control
				if scroll.get_global_rect().end.y > nav.get_global_rect().position.y + 1.0:
					spill.append("scroll overlaps navigation")
				if not spill.is_empty():
					problems.append("%s %s %s %s" % [scene, language, logical, spill])
				page.queue_free()
				await _runner.get_tree().process_frame
	_check.call(problems.is_empty(), "Duels fits EN/TR from 360x640 to tablet above the navigation %s" % [problems])

	_view.queue_free()
	TranslationServer.set_locale(saved_locale)
	OnlineService.set("_base", saved_base)
	OnlineService.features = saved_features
	OnlineService.player = saved_player


func _row(screen: Node, metric: String) -> Array:
	var row: Node = screen.find_child("Comparison", true, false).find_child(metric, true, false)
	return [(row.find_child("Own", true, false) as Label).text, (row.find_child("Opponent", true, false) as Label).text]


func _mount(scene: String = DUELS) -> SafeScreen:
	var screen := (load(scene) as PackedScene).instantiate() as SafeScreen
	_view.add_child(screen)
	for frame: int in range(3):
		await _runner.get_tree().process_frame
	return screen


func _values(screen: Node) -> Array:
	var values: Array = []
	var grid: Node = screen.find_child("DuelStats", true, false)
	if grid != null:
		for tile: Node in grid.get_children():
			values.append((tile.find_child("Value", true, false) as Label).text)
	return values


func _cards(screen: Node) -> Array:
	var list: Node = screen.find_child("DuelList", true, false)
	return [] if list == null else list.get_children().filter(func(node: Node) -> bool:
		return node.find_child("StatusPill", true, false) != null and not node.is_queued_for_deletion())


func _pills(screen: Node) -> Array:
	return _cards(screen).map(func(card: Node) -> String:
		return ((card.find_child("StatusPill", true, false) as Node).find_child("PillText", true, false) as Label).text)


func _overflow(node: Node, width: float, spill: Array[String]) -> void:
	if node is Control and (node as Control).is_visible_in_tree():
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and (rect.position.x < -1.0 or rect.end.x > width + 1.0):
			spill.append(String(node.name))
	for child: Node in node.get_children():
		_overflow(child, width, spill)

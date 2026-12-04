extends SafeScreen

var receipt: Dictionary = {}
var _rp_label: Label
var _shown_rp: int


func _ready() -> void:
	super()
	header("OS20_RESULT_TITLE", SceneRouter.ranked_dashboard)
	if receipt.is_empty():
		ProgressionWidgets.text(content, "OS19_REQUEST_FAILED")
		ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition, true)
		return
	var status: String = str(receipt.get("status", ""))
	if status != "ACCEPTED":
		ProgressionWidgets.text(content, "OS20_SUBMISSION_%s" % status)
		ProgressionWidgets.action(content, "OS20_PLAY_AGAIN", SceneRouter.ranked_dashboard, true)
		ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition)
		return
	var rating: Dictionary = receipt.get("rating", {}) if receipt.get("rating") is Dictionary else {}
	var previous: int = int(rating.get("previous_rating", 0))
	var current: int = int(rating.get("current_rating", previous))
	var delta: int = int(rating.get("rating_delta", current - previous))
	_shown_rp = previous
	var badge := RankedLeagueBadge.new()
	badge.league_id = str(rating.get("current_league", "bronze"))
	badge.custom_minimum_size = Vector2(160, 160)
	content.add_child(badge)
	ProgressionWidgets.text(content, "OS20_LEAGUE_%s" % str(rating.get("current_league", "bronze")).to_upper(),
		DesignTokens.HEADING)
	_rp_label = label(tr("OS20_RP_VALUE") % previous, DesignTokens.TITLE, DesignTokens.REWARD)
	var delta_label := label(("+%d RP" if delta >= 0 else "%d RP") % delta, DesignTokens.HEADING,
		DesignTokens.PRIMARY if delta >= 0 else DesignTokens.ERROR)
	if bool(rating.get("promoted", false)):
		ProgressionWidgets.text(content, "OS20_PROMOTED", DesignTokens.BODY, DesignTokens.PRIMARY)
	elif bool(rating.get("demoted", false)):
		ProgressionWidgets.text(content, "OS20_DEMOTED", DesignTokens.BODY, DesignTokens.ERROR)
	var stats: Dictionary = rating.get("stats", {}) if rating.get("stats") is Dictionary else {}
	ProgressionWidgets.text(content, tr("OS20_RESULT_ACCURACY") % [
		int(stats.get("correct", receipt.get("score", 0))),
		int(round(float(stats.get("accuracy", 0.0)) * 100.0)),
	])
	var reaction: Variant = stats.get("average_reaction_ms")
	ProgressionWidgets.text(content, tr("OS20_STAT_REACTION") % (int(reaction) if reaction != null else 0),
		DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(content, tr("OS20_RESULT_BREAKDOWN") % [
		int(stats.get("correct", 0)), int(stats.get("incorrect", 0)), int(stats.get("timeouts", 0)),
	], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var season_id: Variant = rating.get("season_id")
	if season_id is String and not str(season_id).is_empty():
		ProgressionWidgets.text(content, "OS24_RP_SEASON_BOUND", DesignTokens.CAPTION, DesignTokens.PRIMARY)
	ProgressionWidgets.action(content, "OS20_PLAY_AGAIN", SceneRouter.ranked_dashboard, true)
	ProgressionWidgets.action(content, "OS19_LEADERBOARDS", SceneRouter.competition_leaderboards)
	ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition)
	if not SettingsService.reduced_motion and previous != current:
		_animate_rp(previous, current)
	else:
		_rp_label.text = tr("OS20_RP_VALUE") % current
	delta_label.visible = true


func _animate_rp(from_value: int, to_value: int) -> void:
	var tween := create_tween()
	tween.tween_method(_set_rp, from_value, to_value, 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_rp(value: int) -> void:
	_shown_rp = value
	if _rp_label != null:
		_rp_label.text = tr("OS20_RP_VALUE") % value

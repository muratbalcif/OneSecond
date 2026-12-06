extends SafeScreen

var receipt: Dictionary = {}


func _ready() -> void:
	super()
	NotificationService.maybe_prompt.call_deferred(&"daily", self) # OS-40 permission explainer moment
	header("OS21_RESULT_TITLE", SceneRouter.daily_dashboard)
	if receipt.is_empty():
		ProgressionWidgets.text(content, "OS19_REQUEST_FAILED")
		ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition, true)
		return
	var status: String = str(receipt.get("status", ""))
	if status != "ACCEPTED":
		ProgressionWidgets.text(content, "OS20_SUBMISSION_%s" % status)
		ProgressionWidgets.action(content, "OS21_BACK_DAILY", SceneRouter.daily_dashboard, true)
		ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition)
		return
	if bool(receipt.get("practice", false)):
		ProgressionWidgets.text(content, "OS21_PRACTICE_RESULT", DesignTokens.HEADING)
		ProgressionWidgets.text(content, tr("OS21_VERIFIED_SCORE") % int(receipt.get("score", 0)))
		ProgressionWidgets.action(content, "OS21_BACK_DAILY", SceneRouter.daily_dashboard, true)
		return
	ProgressionWidgets.text(content, tr("OS21_VERIFIED_SCORE") % int(receipt.get("score", 0)),
		DesignTokens.TITLE, DesignTokens.PRIMARY)
	var stats: Dictionary = receipt.get("stats", {}) if receipt.get("stats") is Dictionary else {}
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
	var rewards: Dictionary = receipt.get("rewards", {}) if receipt.get("rewards") is Dictionary else {}
	ProgressionWidgets.text(content, tr("OS21_REWARD_TOTAL") % int(rewards.get("total_sc", 0)),
		DesignTokens.HEADING, DesignTokens.REWARD)
	var streak: Dictionary = receipt.get("streak", {}) if receipt.get("streak") is Dictionary else {}
	ProgressionWidgets.text(content, tr("OS21_STREAK_CURRENT") % int(streak.get("current", 0)),
		DesignTokens.BODY, DesignTokens.WARNING)
	ProgressionWidgets.action(content, "OS21_VIEW_LEADERBOARD", SceneRouter.competition_leaderboards, true)
	ProgressionWidgets.action(content, "OS21_BACK_DAILY", SceneRouter.daily_dashboard)
	ProgressionWidgets.action(content, "OS19_COMPETITION", SceneRouter.competition)

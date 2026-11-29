extends BaseMiniGame

static var attempts: int


func is_challenge_valid() -> bool:
	attempts += 1
	return false

class_name MonetizationRewardConfig
extends Resource

@export_range(0, 1000, 1) var daily_bonus_sc: int = 50
@export_range(0, 1000, 1) var double_coins_max_sc: int = 100
@export_range(0, 1000, 1) var shop_bonus_sc: int = 25
@export_range(0, 20, 1) var shop_bonus_daily_limit: int = 5
## Combined daily cap for currency rewards (shop + daily bonus); the server enforces the same number.
@export_range(0, 20, 1) var currency_reward_daily_limit: int = 5
@export_range(0, 10, 1) var cosmetic_trial_daily_limit: int = 1
@export_range(1, 86400, 1) var cosmetic_trial_seconds: int = 1800
@export_range(0, 100, 1) var rewarded_max_per_day: int = 8
@export_range(0, 86400, 1) var rewarded_cooldown_seconds: int = 60

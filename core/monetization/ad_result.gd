class_name AdResult
extends Resource

@export var request_id: String = ""
@export var placement_id: String = ""
@export var format: AdFormat.Value = AdFormat.Value.REWARDED
@export var state: AdState.Value = AdState.Value.IDLE
@export var error_code: String = ""
@export var provider_transaction_id: String = ""
@export var reward_type: String = ""
@export var reward_amount: int = 0
@export var paid_value_micros: int = 0
@export var currency_code: String = ""
@export var event_type: StringName = &""


func is_reward_earned() -> bool:
	return event_type == &"AD_REWARD_EARNED" and reward_amount > 0 and not reward_type.is_empty()

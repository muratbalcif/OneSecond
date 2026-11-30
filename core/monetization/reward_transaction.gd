class_name RewardTransaction
extends Resource

enum State { CREATED, SHOWING, REWARD_PENDING, VERIFIED, GRANTED, FAILED, EXPIRED }

@export var reward_transaction_id: String = ""
@export var request_id: String = ""
@export var local_profile_id: String = ""
@export var placement_id: String = ""
@export var reward_type: String = ""
@export var reward_amount: int = 0
@export var source_run_id: String = ""
@export var provider_id: String = ""
@export var provider_transaction_id: String = ""
@export var created_at_utc: int = 0
@export var utc_day: String = ""
@export var verification_status: String = "LOCAL_ONLY"
@export var state: State = State.CREATED

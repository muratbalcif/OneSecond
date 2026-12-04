class_name AdEntitlementPolicy
extends RefCounted

## Remove-ads entitlement gate for forced formats (banner + interstitial). Rewarded stays opt-in.

const REMOVE_ADS: String = "entitlement_remove_ads"


func owns_remove_ads(entitlements: EntitlementService, profile_id: String = "") -> bool:
	if entitlements == null:
		return false
	for candidate: String in _profile_candidates(profile_id):
		if entitlements.has_entitlement(REMOVE_ADS, candidate):
			return true
	return false


func forced_ads_allowed(entitlements: EntitlementService, ads_may_request: bool, profile_id: String = "") -> bool:
	return ads_may_request and not owns_remove_ads(entitlements, profile_id)


func _profile_candidates(profile_id: String) -> PackedStringArray:
	var ids := PackedStringArray()
	if not profile_id.is_empty():
		ids.append(profile_id)
	# Offline purchases and grants use the local profile id.
	if profile_id != "local-profile":
		ids.append("local-profile")
	return ids

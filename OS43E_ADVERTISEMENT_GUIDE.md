# OS-43E Advertisement Operations

Open **Applications → Reflex Rush → Advertisements**. Viewing policies uses `liveconfig.read`, editing requires `liveconfig.ads.write`, and SSV analytics uses `analytics.read`. Per-player reward records require both player and purchase read access.

## Prepare and publish

1. Start a draft from the latest published policy. Choose banner, interstitial, rewarded continue and double score, shop bonus, daily bonus and approved placements. Set the required cadence, first-games grace, time intervals, caps, and optional minimum client version.
2. Save the draft and read its server validation and diff. Publishing is available for newer drafts that pass validation. An older draft is rejected with `409 CONFIG_STALE_DRAFT`. Create a newer draft when replacing policy.
3. Confirm **Publish validated policy** with an audit reason. Check both the history's published version and the version returned by the responding API.
4. Confirm adoption in an OS-43D staging client using its debug diagnostics. The Studio cannot observe which version a device applied. Device compatibility, refresh timing and offline caches can create a delay. Older clients that lack LiveOps support do not apply the remote placement settings.
5. To restore an earlier published policy, open the superseded version and inspect its diff and compatibility floor. Confirm **Restore this policy as a new version**. Rollback publishes a new version and retains history.

Policy can tighten shipped limits. It cannot override consent, Remove Ads, competitive restrictions, local provider settings, or signed SSV verification. The backend sets reward amounts at deployment. Its current rules grant 25 SC for shop bonus and 50 SC for daily bonus. The form edits eligibility and limits.

## Emergency stop

Choose **Prepare emergency ad stop**. This creates a draft that disables supported placements and sets both server SSV daily limits to zero. It has a separate validation and publish step. Publishing takes effect on the backend, including for subsequent SSV processing. Compatible clients must refresh to apply their placement policy. Verify the API version and the staging client's applied version. Restore a previous policy through version history when the incident is resolved.

## Interpreting metrics

The **Verified reward records** panel uses stored SSV grant counts and SC amounts grouped by reward, placement and status. Players with authorized support access can be looked up by UUID to inspect recent persisted rewards. The reporting API has no detail feed for duplicate or rejected callbacks. Reward counts cannot be used to infer impression volume, revenue, eCPM or fill.

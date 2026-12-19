# OS46 Admin Integration

Nothing was deployed.

## Backend (`backend/`)

- Catalog version `os46-1`: 83 games with category, mechanic, names and minimum duration. Enable/disable, weight, level range, modes, durations and versioned publishing work for the new games as before.
- `minigame_selected` accepts three optional fields: `fingerprint`, `relaxed`, `rejected`.
- `/analytics/minigames` also returns `diversity`: unique games per session, repeats within 10 rounds, mechanic repeats, category streaks, new-question rate, failed generations, completion, average reaction, category shares and relaxed rules. Rates are `null` without data.
- Single-game practice is reported as mode `practice`, so it does not look like a rotation fault.

**Migration**: `20261220120000_os46_rotation_telemetry` adds three nullable columns to `AnalyticsEvent`. No data is rewritten.

## MZG Studio (`mzgstudio/apps/admin`)

Mini Games has a new **Diversity** tab with those values, category distribution, most to least shown games and games not shown. The game detail shows category and mechanic. It uses existing endpoints, so the gateway and permissions are unchanged. With an older backend or no data the tab says so.

The changes are uncommitted on that repository's current branch, `fix/play-billing-lifecycle`.

## Release order

1. Apply the migration and deploy the backend. The old backend rejects analytics from the new app.
2. Deploy MZG Studio.
3. Release the app.
4. Only then publish a mini-game config that names a new game, with `min_client_version` set to that release. **Older apps reject a whole config that contains an unknown game.**

## Limits

- The category is read-only in the admin, because records depend on it.
- Analytics come only from players who consented.
- Filtering the diversity report by level removes rounds in between, so repeat rates are only meaningful without that filter.

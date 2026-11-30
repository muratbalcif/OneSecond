# Cloud sync

A verified account owns its operation stream. Devices submit bounded
batches with a device ID, operation ID, operation type, schema version,
base revision and payload. A serializable transaction assigns revisions and
stores an operation digest. Identical retries return the assigned revision.
Reusing an ID with altered content conflicts. Pull pages are ordered by
revision and isolated by player.

The current operation schema accepts allowlisted preferences and unverified
local-statistics projections. A stale preference operation conflicts and
requires an explicit pull and rebase. Local statistics remain attributed to
their operations and have no competitive effect. Raw XP, entitlement claims,
tokens and verified score changes are rejected by the operation schema.
XP synchronization from validated progression transactions remains follow-up
work.

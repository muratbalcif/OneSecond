# Security and privacy

Keep service accounts, API signing keys and deployment environment files
outside the repository. Use HTTPS and verified Firebase credentials. Scope
all data reads and mutations to the authenticated account, explicit
participants or public visibility. Take authorization and feature flags from
the server. Record moderation actions in the backend and restrict report
access to administrators.

Local saves and synchronized projections cannot update verified scores.
Server replay validates event consistency, deadline bounds and the supported
 ruleset. It cannot independently verify physical touches or prove human
play. Keep ranked feature flags disabled until release validation and
operational review are complete.

Accounts can request server data export and deletion. Secure backups with
the same access controls as the live database and define a backup expiry
before rollout. Keep logs free of bearer tokens and service account details.

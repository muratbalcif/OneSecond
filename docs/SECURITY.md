# Security and privacy

Keep service accounts, API signing keys and deployment environment files
outside the repository. Use HTTPS and verified Firebase credentials. Scope
all data reads and mutations to the authenticated account, explicit
participants or public visibility. Take authorization and feature flags from
the server. Record moderation actions in the backend and restrict report
access to administrators.

Firebase Android and iOS client configuration is embedded in shipped apps and
is not a service-account credential. Restrict its API key to the expected
Android package and signing certificate or iOS bundle ID, and to the Firebase
APIs the app uses. Keep downloaded client configuration out of commits unless
the repository's release process explicitly requires it; never commit service
account JSON, signing keys, refresh tokens or publisher credentials.

Local saves and synchronized projections cannot update verified scores.
Server replay validates event consistency, deadline bounds and the supported
 ruleset. It cannot independently verify physical touches or prove human
play. Keep ranked feature flags disabled until release validation and
operational review are complete.

Accounts can request server data export and deletion. Secure backups with
the same access controls as the live database and define a backup expiry
before rollout. Keep logs free of bearer tokens and service account details.
API logs should contain request IDs and sanitized event names only; do not log
authorization headers, request bodies containing identity or purchase data,
provider receipts, or raw upstream errors.

Review dependency advisories with `npm audit` in `backend/` before releases.
OS-13 pins patched NestJS and Firebase Admin releases and applies scoped Prisma
CLI overrides for `deepmerge-ts` and `effect`; re-run `prisma generate`, backend
tests, and the audit whenever these overrides or Prisma are upgraded. See the
[OS-13 release checklist](OS13_RELEASE_CHECKLIST.md) for evidence and remaining
device checks.

# Save migration

## OS-11 profile version 5

SaveStore version 5 preserves all previous version-4 profile fields and adds two independently versioned sections: `cosmetics` (`schema_version: 1`, inventory, equipped loadout, pending entitlements, catalog version) and `economy` (`schema_version: 1`, SC transactions, digests/archive, purchase receipts). Both sections are committed in one atomic profile replacement. Old profiles receive the 200 SC initial grant under a stable local-profile transaction ID once. OS-09 cosmetic rewards are imported while their legacy IDs remain preserved. Future nested section versions are protected from overwrite.

`tests/os11_migration.gd` verifies version-4 migration, previous records/progression retention, local reward carryover, reloading and future-version protection. The previous save corruption quarantine behavior remains covered by the shared smoke suite.

OS-09 writes profile format 4 with a versioned progression section. The existing
version 1 and 2 record migrations still run. Version 3 keeps the canonical
competitive records, mode performance and preferences when progression first
writes the profile. Unknown top-level and preference fields survive a save.
Validated Classic high scores seed Classic achievement progress. Historical
session totals lack OS-09 eligibility markers, so they remain in the preexisting
statistics views. New progression counters and XP start tracking with OS-09.

The store writes XP, reward state, and records into one temporary JSON file and
atomically replaces the profile. The progression service publishes changes after
the replacement succeeds and restores its previous in-memory state if writing
fails. A future outer profile is read-only. A future progression section remains
opaque and the application can still persist compatible game preferences.

Malformed outer files use the existing quarantine and default-profile recovery.

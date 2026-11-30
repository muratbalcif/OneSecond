# Save migration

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

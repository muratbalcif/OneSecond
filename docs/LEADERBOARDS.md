# Leaderboards

PostgreSQL stores accepted scores. The partition joins mode, duration, category,
challenge, ruleset, competitive policy, capability and assistance. Time windows
apply UTC boundaries for daily, weekly and monthly views, with stored season
boundaries for seasonal views. All-time queries retain historical scores.

A PostgreSQL window query selects each player's best score, computes equal
competition ranks for equal scores, and orders tied records by public code.
Queries return up to 100 rows, cursor pages, a personal result or rows around
the current position. Public rows include avatar, display name, ISO country,
derived progression level and score. The friend view includes accepted
friendships and the current player. Country scope uses opt-in profile country.
Both block directions, account deletion status and profile visibility are
applied before ranking.

Redis caches board pages for about 20 seconds using a per-partition version
key (`os:lb:ver:<partition>`). Accepting a competitive score increments that
version so stale pages miss. Cache failures never block ranking.

`board=rp` reads server `RankedRating` points (all-time only). Score boards keep
daily/weekly/monthly/seasonal windows. Accepting a ranked ladder run also
increments `os:lb:ver:ranked-rp`.

Online daily manifests are a separate v1 canonical ranked target sequence. The
seed and selected date are fixed at issue time. Each accepted replay may
improve the duration-specific ranking, while a unique player and UTC date row
identifies the first accepted daily result. OS-09 offline daily records never
become verified by migration.

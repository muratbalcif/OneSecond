# Weekly challenges

A weekly challenge opens Monday at 00:00 UTC and uses the ISO week-year, week number and generator version. For example, `weekly:2026-W49:v1` starts November 30, 2026 UTC. The challenge rotates independently of the five weekly missions.

Each week selects three distinct objectives from five configured candidates. Candidates cover 150 successful rounds, 10 eligible runs, four distinct modes, five daily challenges or a 20-round correct streak. The generator sorts the candidates by SHA-256 of the versioned week key and objective ID, then takes the first three. Every objective exposes its own target and saved counter. The saved set remains fixed throughout the week.

The first completion of the full objective set records the weekly completion and earns one 500 XP reward. Players can claim the earned reward after the period ends. Incomplete objectives expire when the next week opens. Rollover uses the persisted calendar high-water date, so setting the clock back does not generate a second reward for a completed week. Device-clock results remain local and unverified.

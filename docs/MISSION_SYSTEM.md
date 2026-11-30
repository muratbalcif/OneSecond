# Mission system

The catalog defines each objective's stable ID, localization key, daily and weekly targets and XP rewards. Daily and weekly mission sets include three and five objectives respectively. A separate three-objective weekly challenge uses the same counter implementation without individual objective XP.

The selector hashes the versioned UTC period key and each objective ID with SHA-256. It sorts candidates lexicographically by digest and selects the requested number of distinct metrics. Its inputs are independent of locale, local ability and microgame input capabilities. The current rotation contains objectives achievable using supported game modes and one-handed play. The duration objective uses a configured duration from the progression rules.

Authoritative events update counters. Distinct categories and modes use a set. Streak objectives keep their best value. Active gameplay time accumulates resolved rounds' active milliseconds, then displays progress in whole minutes. The daily challenge objective counts the first completion per UTC date. Navigation and pause duration contribute zero time.

Mission rewards become available when an objective reaches its configured target. The period and objective identify one transaction in the ledger. The active set expires at rollover. Earned unclaimed reward transactions stay claimable.

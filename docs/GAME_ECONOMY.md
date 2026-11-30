# Second Coins economy

Second Coins (`SC`) are earned-only, integer-valued, have no cash value, and cannot be transferred, withdrawn or exchanged. There are no ads, real-money APIs, paid loot boxes, subscriptions or purchases in this phase.

| Event | Reward | Repeatable cap |
|---|---:|---|
| First local profile | 200 SC | One time, idempotent transaction ID |
| Successful eligible competitive round | 1 SC | 250 repeatable SC per UTC day |
| Meaningful eligible competitive run | 5 SC | Same daily cap |
| First daily challenge completion | 75 SC | Once per challenge ID |
| Daily mission | 10–30 SC | Configured; mission claim integration remains pending |
| Weekly mission | 30–100 SC | Configured; mission claim integration remains pending |
| Weekly challenge | 250 SC | Configured; weekly claim integration remains pending |
| Achievement | 10–100 SC | Unique achievement transaction |

`data/economy/economy_rules.tres` is the source for configured values. Zen practice produces no repeatable rewards. Round rewards are attached to the progression event ID and only eligible competitive configurations qualify. Failed/skipped rounds do not create SC. The daily cap is enforced when applying ledger transactions; it does not stop gameplay.

Online wallet purchases must use the server-authoritative balance. Backend routes, schema and migration are implemented, but the Godot online client adapter and pending-reward synchronization are not. When signed in, the current client purchase path returns `SYNC_REQUIRED` instead of spending local balance as if it were server-confirmed.

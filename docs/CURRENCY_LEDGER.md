# Currency ledger

`CurrencyLedger` is the client-side authority for local-only SC. It accepts only positive integer SC transactions with a stable transaction ID, source, timestamp, schema version and synchronization state. Balance is derived by replay, not stored as a trusted mutable number. Duplicate transaction IDs, overdrafts, malformed rows and invalid refunds are rejected. Repeatable earnings are capped by UTC day; one-time rewards do not consume that cap.

Ledger states are `LOCAL_ONLY`, `SYNC_PENDING`, `SERVER_CONFIRMED` and `SYNC_CONFLICT`. Offline local transactions are `LOCAL_ONLY`. The ledger preserves deduplication digests and an auditable archive during compaction. JSON profile sections are written through `SaveStore`'s temporary file and atomic rename; failed replacement rolls back in-memory state.

PostgreSQL uses a non-negative `CurrencyWallet`, immutable `CurrencyTransaction` rows, player-scoped unique transaction IDs and serializable purchase transactions. It does not accept client-supplied wallet balances or prices. The local wallet is not merged with an online wallet.

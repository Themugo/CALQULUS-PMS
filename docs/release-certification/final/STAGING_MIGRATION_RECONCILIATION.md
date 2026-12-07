# Staging Migration Reconciliation

Status: `EXTERNAL_REQUIRED`

No authorized staging database connection was available in the execution environment. No migration-history table was queried and no live schema reconciliation was performed. The static migration-chain audit passed for 324 SQL files, but explicitly reports `LIVE_RECONCILIATION_REQUIRED`.

Required: approved staging database URL/credentials, operator authorization, and a non-production target confirmation.

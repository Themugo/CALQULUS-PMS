# Database and Migration Certification

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


## Provenance (git history now available: 579 commits)
`evidence/migration-provenance.json` lists, for every file: SHA-256, first commit/date, every commit touching it, manifest state, statement-level operations and a risk class.

| Provenance | Count |
|---|---|
| Single git commit | 203 |
| Modified after creation in git | 100 |
| Unpushed (ZIP only, no git provenance) | 21 + 2 new today |

| Manifest state (`docs/audits/MIGRATION_FILE_INTEGRITY.json`, generated 2026-09-03) | Count |
|---|---|
| Matches | 150 |
| Changed | 8 |
| Not in manifest | 166 |

**The 8 "modified":** 7 were created at their current names in commit `32a4caa` (2026-11-16, "unique ordered migrations") which renumbered duplicate versions (e.g. version `20260903000031` previously held two files). The manifest committed in the same commit does not match those committed files, so the manifest itself is unreliable for them. The 8th (`20260811000003`) was edited in place in 4 commits. Every ZIP migration that exists on `main` is byte-identical to `main`. **The integrity manifest was NOT regenerated** (per brief).

**Destructive candidates:** statement-level inspection (comments and function bodies stripped) leaves **3** data-loss operations, all June 2026 and already in history: `DROP COLUMN agency_id` ×2, `DROP COLUMN can_manage_tenants`. Earlier "TRUNCATE" hits were `REVOKE … TRUNCATE` (hardening). 254 files are schema/privilege changes, 67 purely additive.

## Fresh-database replay (new evidence)
`supabase/tests/harness/replay_migrations_local.py` + `local_pg_supabase_shim.sql` on PostgreSQL 16.15 (live is 17.6):
* **326/326 migrations applied in order, 0 failures** (`evidence/migration-replay-final.json`).
* 236 public tables, all with RLS enabled.
* 10 SQL test files (`supabase/tests/rls/*.sql`) behave as intended (outputs in `evidence/sql-tests/`).

## New migrations (not applied anywhere but the local replay)
| File | Purpose | Data change | Reversible |
|---|---|---|---|
| `20261207000001_fix_sync_tenant_payment_details_target.sql` | Restore upsert into `tenant_payment_details`; keep 048 authz; owner-only | None | Yes (re-apply 048 body) |
| `20261207000002_lock_anonymous_tenant_writes.sql` | Drop unrestricted insert policy; revoke anon writes on tenants; revoke anon EXECUTE on wrapper | None | Yes |

## BLOCKED
* Live ledger comparison (`supabase_migrations.schema_migrations`) — project hibernated / timeouts.
* Which of the renumbered versions were applied live with old content — requires the ledger plus `statements` column.
* Approval to apply 23 unapplied migrations (051–070, 20261206000001, 20261207000001/2). **Apply to a staging branch first.** `supabase db push` will treat versions as ordered; all 23 sort after `main`'s latest (`20260909000050`).

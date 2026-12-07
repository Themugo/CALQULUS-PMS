# Migration Forensic Reconciliation

- Execution timestamp: 2026-12-07T03:45:34+00:00
- SQL migration files: 324
- Changed since recorded manifest: 8
- New/unrecorded since recorded manifest: 166
- Removed: 0
- Total manifest discrepancies: 174
- Git history and staging migration table: unavailable; provenance remains unresolved.

## Changed migrations

- `20260811000003_auth_privileged_action_hardening.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260902000005_atomic_invoice_creation_v2.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260903000031_phase47_48_tenant_portal_lease_convergence.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260903000037_phase55_landlord_portal_atomic.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260903000041_phase70_71_platform_admin_tier_atomic.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260903000066_phase83_residual_mutations_atomic.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260903000067_phase84_residual_mutation_convergence.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.
- `20260903000070_phase88_privileged_execution_hardening.sql` — `PROVENANCE_UNRESOLVED`; original Git blob, review/approval and deployed checksum unavailable.

## New/unrecorded migrations

The current integrity report lists 166 new/unrecorded migration files. Their filenames and SHA-256 values are inventoried in `UNRECORDED_MIGRATIONS_REGISTER.csv`. The inventory is explicitly a missing-provenance register, not an approval or rejection of those migrations.

## Safety decision

No migration file was restored, rewritten, deleted, marked applied, or approved. The integrity manifest was not regenerated. Migration integrity remains FAIL until authoritative Git provenance and authorized staging applied-state reconciliation are available.

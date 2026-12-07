# CALQULUS PMS — Final Release Certification

**Status: PARTIALLY CERTIFIED — BLOCKED**  
**Execution timestamp:** 2026-12-07T03:45:34+00:00  
**Source baseline:** `CALQULUS-PMS-FULL-UPDATED-EXECUTION-20261207.zip`

## Verified static passes
- Migration chain audit: PASS — 324 SQL migrations; zero unexpected duplicate versions, malformed filenames or ordering warnings. Live `schema_migrations` reconciliation is still required.
- Security boundary audit: PASS.
- Cross-role isolation static audit: PASS.
- Staging readiness static audit: PASS — 324 migrations; 42 `verify_jwt=false` functions require endpoint-by-endpoint review.
- Final static security audit: PASS — 821 application source files and 324 migration files.
- Secret supply-chain static audit: PASS.
- Runtime dependency governance audit: PASS with runtime freshness marked EXTERNAL_REQUIRED.
- Dependency provenance static audit: PASS.

## Failures and blockers
- Migration integrity: FAIL — 8 changed entries, 166 new/unrecorded entries, 0 removed entries.
- Git authority: BLOCKED — candidate repository URL identified, but network DNS prevented fetching Git history.
- Node runtime: BLOCKED — Node v22.16.0 is below locked dependency requirements; Node download DNS failed.
- Clean `npm ci`: BLOCKED; not executed under a compatible runtime.
- TypeScript, lint, tests and production build: NOT CERTIFIED.
- Staging migration execution, existing-data migration, backup restore and live RLS: BLOCKED — no authorized staging access or backup.
- Browser E2E and payment sandbox: NOT RUN.
- Production release certification: FAIL — 2 failures and 10 external requirements.
- External evidence binding and deployment drift: unresolved.
- Independent attestation and human approval: not supplied.

## Release decision

**Production release is NOT recommended.** No production deployment, production migration, or production data/configuration change was performed. Static audit passes are not a substitute for live staging, application or financial certification.

See `EXECUTION_TRACKER.md` and `KNOWN_LIMITATIONS_AND_BLOCKERS.md` for the current status and required dependencies.

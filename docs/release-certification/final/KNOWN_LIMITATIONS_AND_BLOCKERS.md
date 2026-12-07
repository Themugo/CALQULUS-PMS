# Known Limitations and Blockers

Execution timestamp: 2026-12-07T03:45:34+00:00

1. **Authoritative Git access:** candidate URL `https://github.com/Themugo/CALQULUS-PMS.git` was found in project documentation, but `git ls-remote` could not resolve `github.com`; branch/commit/PR approval history remains unverified.
2. **Migration provenance:** 8 changed migrations and 166 unrecorded migrations remain unresolved; the full current unrecorded list is in `UNRECORDED_MIGRATIONS_REGISTER.csv`.
3. **Node runtime:** environment has Node v22.16.0; dependency requirements need Node 22.22.2+ (or a compatible supported Node 24 runtime). Download attempt failed because `nodejs.org` DNS could not resolve.
4. **Clean install:** `npm ci` was not rerun because the runtime could not be upgraded; no complete `node_modules` tree is present.
5. **TypeScript, lint, unit/integration tests and build:** NOT CERTIFIED; required dependencies are unavailable.
6. **Staging:** no staging/database environment variables or credentials were present. No staging connection or live migration reconciliation was performed.
7. **Backup/restore:** no authorized representative backup or isolated restore target was supplied.
8. **Live RLS and Edge Function authorization:** static audits passed where applicable, but live tests of tenant isolation and the 42 `verify_jwt=false` functions remain outstanding.
9. **Browser E2E and payment sandbox:** not run; no test environment/credentials supplied.
10. **Release evidence:** production release certification remains FAIL (2 failures, 10 external requirements); external evidence binding and deployment drift are unresolved.
11. **Human approval:** no independent attestation or release approval was supplied.

No production data, production configuration, or production deployment was modified.

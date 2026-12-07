# Automated Test Results (actual runs)

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| Gate | Command | Baseline (ZIP as supplied) | Final |
|---|---|---|---|
| Clean install | `npm ci --no-audit --no-fund` | PASS | PASS |
| TypeScript | `npm run typecheck` | **FAIL** (3 errors) | **PASS** |
| Lint | `npm run lint` | **FAIL** (12 errors, 9 warnings) | **PASS** (0 errors, 9 warnings `react-refresh/only-export-components`) |
| Unit/integration (Vitest) | `npx vitest run` | 2,142 pass · 25 fail · 2 skip (2,169) | **2,166 pass · 10 fail · 2 skip (2,178)** |
| Production build | `npm run build` | PASS | PASS (`dist/`, sw.js, 26 precache entries) |
| npm audit | `npm audit` | 23 (1 crit, 4 high) | 5 (1 high dev-only `tar`, 4 moderate) → `--audit-level=high` exits 1 |
| Migration integrity script | `node scripts/verify-migration-integrity.mjs` | FAIL (8 changed vs stale manifest; live BLOCKED) | unchanged by design |
| Fresh-DB migration replay | `replay_migrations_local.py` | — | **326/326 applied** |
| SQL RLS/financial tests | `psql -f supabase/tests/rls/*.sql` | 2 files errored on real defects | **10/10 behave as intended** |
| Browser E2E (system Chrome, public specs) | `playwright test -c <local chrome config> <7 specs>` | — | 60 pass · 17 fail · 24 skip |
| Browser E2E (authenticated, payments) | — | — | BLOCKED (no backend/credentials) |
| Load tests (k6) | — | — | NOT TESTED |
| Deno Edge Function tests | — | — | NOT TESTED (no Deno) |

Remaining unit failures (10) are listed in UI-UX-AND-ACCESSIBILITY-AUDIT.md; none are in financial, security or isolation suites. Skipped: 2 (pre-existing `it.skip`). Remote `main` passes the 12 originally failing UI files (99/99), confirming those failures came from the unpushed 2026-12-06 work.

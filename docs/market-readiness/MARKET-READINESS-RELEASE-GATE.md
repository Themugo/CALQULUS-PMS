# Market-Readiness Release Gate

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


**Overall: NOT READY FOR MARKET.** A release *candidate* branch exists locally; production gates are blocked by owner actions and live-environment access.

| Gate | Required | Status | Evidence / reason |
|---|---|---|---|
| Source authority | Verified | **PASS** | main @30b5ef3 + ZIP delta as reviewable commits |
| Runtime | Compatible | **PASS** | Node 22.23.5; engines aligned |
| Dependency installation | Clean | **PASS** | `npm ci` |
| TypeScript | Passing | **PASS** | |
| Lint | Passing | **PASS** | 0 errors |
| Unit tests | Passing | **FAIL** | 10 design-contract failures (identity decision) |
| Integration tests | Passing | **PASS (local)** | SQL tests on replayed schema; live BLOCKED |
| Browser E2E | Passing | **FAIL** | 17 failures; authenticated journeys BLOCKED |
| Business workflows | Certified | **BLOCKED** | no live backend |
| Financial correctness | Certified | **BLOCKED** | logic PASS locally; provider/live outstanding |
| Payment integrity | Certified | **BLOCKED** | no sandbox credentials |
| RLS and tenant isolation | Certified | **BLOCKED** | PASS locally; live not verifiable |
| Edge Function security | Certified | **BLOCKED** | source PASS; 0 deployed live |
| Migration integrity | Certified | **BLOCKED** | replay PASS; live ledger unreachable; 23 migrations unapproved |
| Generated database types | Reconciled | **FAIL** | 146/236 tables |
| Secret scanning | No unresolved critical exposure | **FAIL** | published credentials need rotation |
| Accessibility | Critical resolved | **FAIL** | serious contrast violations |
| Responsive UI | Critical resolved | **NOT TESTED** (manual) | |
| External integrations | Classified & verified | **BLOCKED** | classified; none verified |
| Backup and restore | Evidence | **BLOCKED** | |
| Production configuration | Verified | **BLOCKED** | |
| Monitoring | Operational | **NOT TESTED** | |
| Rollback | Prepared | **PASS (documented)** | ROLLBACK-AND-INCIDENT-PLAN.md |
| Commercial onboarding | Verified | **NOT TESTED** | |
| Legal and privacy | Reviewed | **NOT TESTED** | no legal review performed |
| Deployment approval | Explicit | **BLOCKED** | not given |

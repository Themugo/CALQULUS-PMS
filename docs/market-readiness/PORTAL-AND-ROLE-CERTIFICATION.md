# Portal and Role Certification

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| Portal | Verified today | Status |
|---|---|---|
| Platform Admin (`/webhost`) | Not offered as a public portal option (unit tests); routes guarded by `minAdminLevel`/`requirePermission`; WebhostAuth re-checks role server-side via `ensureSignedInRole(["webhost"])` (a failing test was a quote-style false alarm, fixed); Public Site Studio now also gates publishing in the UI (route + RPC already enforced) | PASS (source/unit) · live BLOCKED |
| Manager | Cross-manager SQL isolation PASS; approval enforcement server-side exists only in **unapplied** migration 062 | PASS local · BLOCKED live |
| Submanager | `submanager_allows` used in RPCs; membership tests pass in unit suite | PASS (unit) · live BLOCKED |
| Landlord | Invitation RPC tests PASS (own email only; foreign user refused) | PASS local |
| Tenant | Tenant isolation SQL PASS; anon tenant insert closed (F5) | PASS local |
| Agency | Unit tests pass; server-side approval relies on migrations incl. 062 (unapplied) | BLOCKED |

Human approval required: applying 062 and the rest of 051–070 to production.

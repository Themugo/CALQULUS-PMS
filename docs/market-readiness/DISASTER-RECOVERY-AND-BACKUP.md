# Disaster Recovery and Backup

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| Item | Status |
|---|---|
| Backup policy docs | Present in repo (prior audits); not re-validated today |
| Actual backup of `hmgpltrjlsescfquqxeg` | **BLOCKED** – project hibernated; no read access |
| Restore test | **NOT TESTED** – no authorised isolated environment with production data |
| Schema rebuild from source | **PASS** – all 326 migrations rebuild an empty database (PG16) — a useful schema-only recovery path, not a data recovery |
| RPO / RTO | Not established with evidence |

Before launch: owner confirms plan tier/PITR, takes a manual backup, and restores it into a separate project to prove recovery.

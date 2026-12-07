# Rollback and Incident Plan

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


* **Frontend:** redeploy previous Vercel deployment.
* **Edge Functions:** redeploy previous version from git tag; `verify_jwt` declarations are in `supabase/config.toml`.
* **Migrations today:** both are additive and carry rollback notes in their headers. 051–070 are mostly `CREATE OR REPLACE`/`REVOKE`/policy changes; rollback = re-apply prior definitions from git (prepare per-file before applying).
* **Payments incident:** disable STK initiation (feature flag/route), keep callbacks enabled so in-flight money is recorded; run `reconcile-paystack` / reconciliation reports; never force balances.
* **Credential incident (current):** rotate, revoke sessions (`auth.sessions`), review `activity_logs` for the three accounts since 2026-06-08.
* Contacts/on-call: not defined in repo — owner to supply.

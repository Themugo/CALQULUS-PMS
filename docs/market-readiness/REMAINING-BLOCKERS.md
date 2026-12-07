# Remaining Blockers

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| ID | Blocker | Owner | Action |
|---|---|---|---|
| **B1** | Published credentials (3 personal accounts incl. platform admin; shared demo password) in public git history since 2026-06-08 | Repository owner | Rotate all four passwords now; revoke sessions; review activity logs; consider making repo private / history rewrite |
| **B2** | Supabase project `hmgpltrjlsescfquqxeg` hibernated; DB calls time out | Owner | Restore/wake the project; confirm whether it is production; grant read access for ledger comparison |
| **B3** | 21 security migrations (051–070) + identity migration unapplied, not on GitHub | Owner + reviewer | Review; apply to staging; then production with approval |
| **B4** | 2 new fix migrations (20261207000001/2) | Owner + reviewer | Same as B3 |
| **B5** | No Edge Functions deployed live | Owner/DevOps | Set secrets; deploy 98 functions |
| **B6** | No provider credentials (M-Pesa/Paystack/Stripe/Resend/SMS) | Owner | Provide sandbox credentials; run sandbox verification |
| **B7** | Portal identity palette decision (2026-12-06 Garnet/Purple/Teal vs CALQULUS Navy/Blue/Cyan/Emerald/Lime); contrast failures | Product owner | Decide; then align tokens, tests and E2E copy |
| **B8** | Push to GitHub not authorised in this session | Owner | Push branch `remediation/market-readiness-20261207` (git bundle supplied) and open a PR |
| B9 | Generated types drift | Engineering (after B2) | `supabase gen types` from staging; reduce `as any` in payments first |
| B10 | Backup/restore evidence, legal/privacy review, commercial onboarding test | Owner / counsel | As listed in release gate |

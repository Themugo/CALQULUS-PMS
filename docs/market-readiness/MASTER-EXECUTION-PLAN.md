# Master Execution Plan

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


## Approach actually executed today
| Order | Batch | Outcome |
|---|---|---|
| P0 | Source authority: cloned public `main` (579 commits), diffed against ZIP, rebuilt history on a remediation branch | DONE |
| P0 | Runtime: aligned `engines`, `.nvmrc`, CI Node pins; clean `npm ci` | PASS |
| P0 | Secrets: removed published credentials, moved demo seed password to a secret, guard test, history scan | DONE (rotation BLOCKED on owner) |
| P0 | Live DB identity: Supabase MCP read-only | BLOCKED (project hibernated; SQL/ledger calls time out) |
| P0/P2 | Edge Functions: exposure declarations, spoof-resistant callback IP, health-check, timing-safe service checks | DONE |
| P1/P2 | Migrations: full provenance from git; fresh-DB replay of all migrations; SQL RLS/financial tests | DONE locally; live ledger BLOCKED |
| P1 | Fixed broken lease/tenant payment sync (runtime failure) | DONE (migration 20261207000001, not applied live) |
| P2 | Locked anonymous tenant writes | DONE (migration 20261207000002, not applied live) |
| P4 | UI regressions from 2026-12-06 work: typecheck/lint, a11y, tests | PARTIAL; identity decision pending |
| P5 | Integrations | Source-reviewed only; no provider verification possible (no credentials) |
| P6 | Gates re-run | See AUTOMATED-TEST-RESULTS.md |
| P7 | Launch | NOT STARTED — gates blocked |

## Next sequence to reach launch
1. Owner: rotate exposed accounts (REMAINING-BLOCKERS B1).
2. Owner: wake/restore Supabase project; provide read access for ledger comparison (B2).
3. Review and approve the 23 unapplied migrations (21 from 2026-12-06 + 2 from today) and apply to **staging** first (B3/B4).
4. Deploy Edge Functions (none are deployed on the live project) (B5).
5. Decide portal identity palette; then close 10 unit + E2E design failures (B7).
6. Provider sandbox verification M-Pesa/Paystack/Stripe (B6), then production smoke.

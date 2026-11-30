# Phase 2 — Outstanding Blockers and Decisions

## Migration-dependent (explicit approval required, none applied)
- **B1 finance scope (D3):** replace `finance_scope_manager_id()` so sub-managers qualify only through `submanager_property_assignments`, and make the money cores filter to assigned properties. Draft written at `docs/manager-desk/PROPOSED_040_finance_scope_alignment.sql` (outside `supabase/migrations/`). Tested on the scratch DB only: a sub-manager with partial assignments gets NULL (denied), full assignment or the manager gets the manager id. APPROVED by owner 2026-11-26 and added as `supabase/migrations/20260909000040_finance_scope_alignment.sql`. Not applied to any live database. Remaining: B2 to B4. **Do not `supabase db push` migration 037 until this is approved**, since 037 is unapplied and carries the gap.
- **B2 039 scope checks (D4) — DONE in migration 041 (scratch-tested, not applied live):** align `request_invoice_adjustment_atomic` and `submit_manager_payment_evidence_atomic` with the assignments table.
- **B3 dashboard RPC (D1) — deposit_refunds fix DONE in migration 041; revenue_mtd alignment still open (client already overrides):** `get_manager_dashboard_stats` references a missing column; fix by joining tenants. Align `revenue_mtd` with cash received.
- **B4 property scoping (reassessed 2026-11-27):** leases are already scoped by property_id (earlier note was wrong). Maintenance is name-scoped in its policy; migration 043 adds a populated property_id but policies are unchanged. Original text:  leases and maintenance_requests link by property name; adding property_id would be a schema change.

## Decisions needed
- Global property selector: blocked on B1 to B4.
- Communications: duplicate-send idempotency and tenant consent/opt-out policy (NOT PRESENT).
- Refund/reversal treatment in collected-rent totals.
- Disclosure of the in-place edit to committed migration 037: confirm acceptable or re-issue as a new migration.

## Production configuration dependencies (all UNKNOWN)
- Live Supabase project hmgpltrjlsescfquqxeg is empty; migrations 037 to 039 and the generate-landlord-statement function are not deployed.
- Supabase CLI returns 404 "Resource has been removed"; relink needed before any deploy.
- M-Pesa, Paystack and SMS/email provider settings and secrets: not inspected.

## Not performed
Stage 6 responsive and accessibility audit; browser-level manager lifecycle test.

## Update 2026-11-27 (owner asked to address all remaining areas)
- Migration 042 (cash revenue in RPC) and 043 (maintenance property link) written and applied to the scratch DB only. Not applied live. Apply order live: 037 to 043; deploy edge function set-tenant-sms-opt-out and send-bulk-sms.
- Still open: email unsubscribe/opt-out for reminder emails not verified (email.ts has no gate); scheduled reminder re-run safety not audited; inbound STOP provider configuration UNKNOWN; cross-request duplicate ledger; a legal consent policy (owner decision); maintenance RLS still keyed by property name; global property selector still not built (needs a decision on keying everything by property_id and a server-side scope parameter for the money RPCs); responsive check covered only empty mock data; sub-manager screens, populated tables and keyboard use not checked.

## Update 2026-11-29 (full source sweep)
- **Live evidence:** still none. The live project timed out from the sandbox, so its state is UNKNOWN. `LIVE_VERIFICATION_RUNBOOK.md` and `live_verification.sql` are ready; you run them, I record the output.
- **Systemic sub-manager pattern (BLOCKED):** `PHASE_2_SUBMANAGER_MEMBERSHIP_ONLY_CHECKS.csv` lists 89 functions and 14 policies that, by text scan, treat any sub-manager membership row as the manager (no permission flag or assignment check found). Migrations 046 and 047 fixed the two central helpers; the rest need one permission-aware helper and an owner decision per function. Treat this as the largest remaining security item before sub-managers are used in production.
- **Behaviour change from 046:** restricted sub-managers lose portfolio-level ledger, payout, budget, vendor and inspection tables.
- **Refunds and reversals:** no rent-payment reversal or refund status exists on payment_transactions (searched statuses, functions and tables); deposit refunds are separate. If rent payments can be reversed in practice, the schema needs a decision.
- **Unallocated cash:** not shown on any screen; counted by an informational query in `live_verification.sql`.
- **Populated browser checks:** dashboard, properties, tenants and maintenance not verified populated.
- **Cold deep link:** unresolved (see coverage matrix).

## Update 2026-11-29 (round 3)

| Item | Status | Detail |
|---|---|---|
| Live evidence | BLOCKED | Live project `hmgpltrjlsescfquqxeg` still times out from the sandbox (list_migrations retried). Nothing applied. Run `LIVE_VERIFICATION_RUNBOOK.md` / `live_verification.sql` yourself. |
| Populated browser checks | BLOCKED (partial) | PostgREST binary cannot be downloaded in the sandbox (GitHub 403), so no faithful backend. Payouts/approvals verified populated earlier; other screens remain unverified with real data. |
| Cold deep link | NOT REPRODUCED/UNRESOLVED | Needs the same faithful backend; root cause not isolated. Role-resolution fallback in `roleResolution.ts` remains the suspect. |
| Wider sub-manager pattern | FIXED on scratch (unapplied live) | Migration 048: `submanager_allows(manager, sub, permission)` replaces membership-only checks in ~82 RPCs and 13 RLS policies; payout/assurance/landlord/property-config RPCs are manager-only. Residual membership uses are team rosters, manager-management RPCs, `auto_assign`, `create_broadcast_campaign_atomic`, `get_org_brand`. **Behaviour change:** restricted sub-managers lose these RPCs until a property-aware check exists. |
| Extra finding | FIXED in 048 | `lease_renewal_cases` select/update policies compared `ms.manager_id = ms.manager_id` (always true): any sub-manager of any manager could read/update all renewal cases. |
| Unallocated cash | FIXED (source) | Dashboard Collections tab shows an "Unallocated cash" card from completed transactions where amount − allocated − credit > 0. |

## Update 2026-11-30

| Item | Status | Detail |
|---|---|---|
| Cold deep link | FIXED (source), verified in browser | Root cause: on cold load the route re-pick effect in `AuthContext.tsx` ran with `user` set but roles not yet loaded, so `pickRoleForPath` returned the "unassigned" tenant fallback; the tenant wildcard redirected to `/portal`, and when the manager role arrived the original URL was gone (landed on `/`). Fix: skip the re-pick until a role or role list exists (non-dev). Evidence (`evidence/cold-deep-link-check.cjs`, manager cold-loading `/payouts`, `/approvals`, `/tenants`, `/properties`): BEFORE every route ended at `/`; AFTER every route stays put. Mock backend with real Postgres RPCs; not a live project. |
| Populated browser checks | PARTIAL | PostgREST cannot be built or downloaded here (source only; no GHC, no docker daemon, release assets 403). Cold-load of populated manager screens now verified for 4 routes; filter/embed-heavy pages still need your own project. |
| Live evidence | BLOCKED | Live project times out again (retried 2026-11-30). Needs you to run the runbook. |

## Update 2026-11-30 (b)
Migration 049: `create_broadcast_campaign_atomic` now requires `can_send_notices` for sub-managers (property scope was already assignment-based). Applied to scratch only. Remaining membership-only references are rosters (team lists, auto-assign candidates), manager-management RPCs and `get_org_brand` (read-only branding).

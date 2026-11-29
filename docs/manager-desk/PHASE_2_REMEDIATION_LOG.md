# Phase 2 — Remediation Log

## Source-only fixes (tested)
| # | File | Change | Test |
|---|---|---|---|
| R1 | `src/features/dashboard/lib/dashboardStats.ts` | `deposit_refunds` queries (supplement + fallback) use `tenants!inner(manager_id)` join instead of the non-existent `manager_id` column | `src/test/staffHome.test.ts` |
| R2 | same | New `fetchCashCollectedThisMonth`; `fetchManagerDashboardStats` wraps the base fetch and overrides `collectedRent`/`collectionRate` with cash received. Scoped sub-managers use the server-derived assigned property ids; RLS remains the enforcement | `src/test/staffHome.test.ts` |

Backward compatible: type unchanged, `revenueMTD` unchanged, falls back to the previous figure if the cash query errors.

## Needs migration / approval (NOT applied)
See `PHASE_2_OUTSTANDING_BLOCKERS.md` B1 to B4. No file was added to `supabase/migrations/`.

## Not changed
Existing migrations, existing tests, the six-group sidebar, Edge Functions, provider settings.

## Migrations added after owner approval (2026-11-26), scratch-tested only, not applied live
- 040 finance_scope_alignment: portfolio money for sub-managers requires assignment to every manager property.
- 041 submanager_scope_checks_dashboard_rpc_fix: adjustment request and payment evidence checks use submanager_property_assignments; dashboard RPC deposit_refunds fixed. Scratch evidence: restricted sub denied on out-of-scope invoice for both functions, allowed in scope; RPC now returns.

## 2026-11-27
- 042 dashboard RPC revenue_mtd / revenue_prev_month now cash-based (scratch: 25000 matches completed payments).
- 043 maintenance_requests.property_id trigger + backfill (additive).
- Source: `send-bulk-sms` sends once per number per request. Response key `skippedNotOwnTenant` renamed `skippedNotOwnTenantOrDuplicate` (no frontend reader found by grep).
- Source: `useAgencyApprovalsQueue` normalises missing arrays; before, a partial RPC payload crashed the Approvals page (found by the render check).
- Evidence script: `docs/manager-desk/evidence/responsive-check.js`.
- 2026-11-27 correction: migration 044 (tenants.sms_opt_out) and its send-bulk-sms filter were REMOVED because the repo already has an opt-out system (communication_opt_outs, gate in sendSms, inbound STOP webhook). The 044 file was my own, unapplied addition from the previous turn; if you already committed it, delete it with `git rm`.
- New edge function `set-tenant-sms-opt-out` (verify_jwt, tenant resolved by id and checked against the caller's effective managers, phone never taken from the request) and a toggle `TenantSmsPreference` on the tenant profile. Reuses record/clear/is_comms_opted_out with source 'admin'. `callerEffectiveManagerIds` is now exported from `_shared/notifyAuthz.ts`.

## 2026-11-28 sweep
- **045 (security):** sub-manager maintenance policy leaked another manager's requests by property-name collision. Fixed in a new migration; scratch-verified for restricted sub, unrestricted sub, manager A and manager F9. My earlier 'not reproduced' note was wrong because the test had no other-manager row with a matching name.
- **044:** rent collected = allocated_amount (excludes advance credit) in dashboard RPC and Today strip; client helper matches. Scratch: overpayment 30000 on a 20000 invoice gave allocated 20000, credit 10000, rent applied 45000 vs cash 55000.
- **Source:** send-bulk-sms now claims a dedup key per manager+number+message per UTC hour (fails closed if the dedup service errors). send-overdue-maintenance-notifications sends one digest per manager per day.
- **Source:** property scope selector (header) + PropertyScopeProvider; options come from RLS-filtered properties; dashboard KPI row narrows to the selected property; Today, ageing and approvals cards remain portfolio-wide and the page says so.
- Findings that needed no change: reminder SMS/email/push already go through the consent gate and a dedup claim (sendChannelOnce / sendOnce); reminder emails carry signed unsubscribe links.
- **046 (security, high):** `can_manage_property_scope` returned TRUE for any row in manager_submanagers regardless of permissions or property assignment, and gates 33 finance/governance/operations tables, several FOR ALL. Reproduced on scratch: a sub-manager with no permissions inserted a treasury_control_settings row for the manager. Fixed deny-by-default (see migration header). Scratch results after the fix: manager writes; no-permission restricted sub reads 0 and writes 0; finance-scope sub (040 conditions) reads but cannot write; other manager reads 0.
- Behaviour change to expect: restricted (property-assigned) sub-managers no longer see portfolio-level ledger, payout batches, budgets, vendors, inspection programs/runs/findings, assets, safety certificates, compliance and risk tables. They keep property-level tables (invoices, tenants, maintenance_requests, work_orders). If a restricted sub-manager screen must show any of these, it needs a property-scoped policy per table (follow-up).

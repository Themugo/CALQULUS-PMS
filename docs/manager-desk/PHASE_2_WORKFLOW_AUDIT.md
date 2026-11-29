# Phase 2 — Manager Operations Desk Workflow Audit (2026-11-26)

Classification key: CONFIRMED, PARTIALLY VERIFIED, UNVERIFIED, NOT PRESENT. Evidence is a scratch Postgres 16 database with all 292 migrations replayed plus demo seed, and static source review. **No live database, provider or production setting was inspected; all are UNKNOWN.** The Manager Operations Desk is NOT declared complete.

## Stage 1 baseline
- The sandbox has no Git repository, so the branch, HEAD and initial `git status` could not be recorded here. Run on your machine: `git status`, `git log -1`, `git diff origin/main -- supabase/migrations`.
- Disclosure: committed migration 037 was edited in place during earlier work (commit 42213f6e). This conflicts with Phase 2 rule 6. No migration file was touched in Phase 2. 037 has never been applied to any real database.
- Baseline tests before Phase 2 changes: 266 files passed, 1 skipped; 2048 tests passed, 2 skipped. After: 2050 passed, 2 skipped. tsc and eslint clean.

## Confirmed defects
1. **D1 (source fixed):** `get_manager_dashboard_stats` and the client fallback filtered `deposit_refunds` by `manager_id`, a column that does not exist. The RPC raises an error on the replayed schema. The fallback now throws on query errors, so the KPI row would have failed entirely. Client queries now join `tenants!inner(manager_id)`. The RPC itself still needs a migration.
2. **D2 (source fixed):** Dashboard "collected rent" counted only fully paid invoices, so partial payments were ignored. Scratch run: a 5,000 partial payment on DEMO-2 left the invoice-based figure at 20,000 while completed cash was 25,000. The client now overrides `collectedRent` with completed `payment_transactions` for the month (same source as the Today strip). `revenueMTD` stays invoice-based.
3. **D3 (needs migration, BLOCKED):** `finance_scope_manager_id()` keys on `submanager_permissions` flags, but RLS keys on `submanager_property_assignments`. A sub-manager with `restrict_to_assigned_properties=false`, `can_view_invoices=true` and only Riverside assigned sees Lakeview in `get_manager_client_money`, though RLS shows them one property.
4. **D4 (needs migration, BLOCKED):** `request_invoice_adjustment_atomic` and `submit_manager_payment_evidence_atomic` (migration 039) check `submanager_permissions.assigned_property_ids`, not the assignments table.
5. **D5 (informational):** the `payments` view is unusable by `authenticated` because it exposes `callback_secret` without a column grant. The frontend does not read it. Safe, not a defect.

## Workflow audit
See `PHASE_2_WORKFLOW_COVERAGE_MATRIX.csv`, which carries the twelve required fields per workflow. Summary of classifications:
- Partial payment recording, review and allocation: CONFIRMED on scratch DB.
- Manager/sub-manager row isolation for properties, units, tenants, invoices, payment_transactions: CONFIRMED on scratch DB for the fixture data.
- Leases and maintenance: PARTIALLY VERIFIED because they are scoped by property name text.
- Payment callback duplicate protection: PARTIALLY VERIFIED (source comments describe a row lock and atomic pending to completed update; no provider run).
- Communications: delivery status per recipient is captured by send-bulk-sms (PARTIALLY VERIFIED); failure replay exists (`retry-notification-failure`); duplicate-send prevention UNVERIFIED (no idempotency key found); consent/opt-out EXISTS (corrected 2026-11-27: opt-out table, inbound STOP webhook, and a send gate inside sendSms; my first grep covered only two functions).
- Inspections, procurement, contractors, audit logs, platform settings, subscriptions: UNVERIFIED (not executed).
- Responsive/accessibility audit (Stage 6): UNVERIFIED, not performed. It needs an authenticated browser session with data.

## Stage 3 property selector
Not implemented. It is BLOCKED because: leases and maintenance use name-based property links; the money RPCs accept no property filter; and D3/D4 show the DB boundary and the RPC boundary disagree. A client-supplied property id must never stand in for a permission check. See `PHASE_2_PROPERTY_SCOPE_MATRIX.csv`.

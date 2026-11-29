# Manager workflow audit, November 2026

Scope of this pass: Phase 1 of the Manager Operations Desk specification, plus the fixes that were clear and low-risk. Read-only audit of source, plus database scenarios run on a local scratch Postgres (never the live Supabase project). No deploy, commit, push or remote database operation was performed.

## What was inventoried

- **Routes:** 69 route entries for the manager and sub-manager roles in `src/app/routes.ts` (manager 40 including 9 redirects, sub-manager 29 including 4 redirects). Full list with component, redirect, guard and sidebar presence: `MANAGER_ROUTE_PERMISSION_MATRIX_2026-11.csv`.
- **Navigation:** the manager sidebar has six groups (Overview, Portfolio, Occupancy, Collections, Operations, Account). Sub-manager items are filtered by permission. Mobile navigation was not inspected in this pass.
- **Permissions:** sub-manager access is enforced at URL level by `ProtectedRoute` using the route's `permission` key, so hidden menu items are not the only gate. Backend enforcement for the new functions was exercised on the scratch database (see test report). Row-level security on the pre-existing tables was not re-tested.
- **Workflows:** 17 workflows with start, transitions, completion, backend and an honest evidence level: `MANAGER_WORKFLOW_COMPLETENESS_MATRIX_2026-11.csv`.

## Findings

| # | Finding | Status |
|---|---|---|
| 1 | The dashboard's fallback stats path turned failed queries into zeros (counts used `count \|\| 0`, maintenance helpers ignored errors). A failure showed as a calm "0". | Fixed: any failed query now throws and the existing error state shows. Test added. |
| 2 | Sidebar "Reports" had no permission while the route requires `view_invoices`, so some staff saw a dead link. | Fixed. Test added. |
| 3 | Attention queue had no pending-approvals item although an authoritative queue now exists. | Fixed: added from the approvals queue, hidden for staff who may not see portfolio money. |
| 4 | Attention queue has no failed payments and no inspections or obligations, and items carry no property, due date or responsible party. Links go to list pages, not records. | Open. See blockers. |
| 5 | "Collected rent" (server RPC `get_manager_dashboard_stats` and the fallback) is the amount of fully paid invoices by paid date. Partial payments received this month are not counted. The Today strip counts completed payments, so the two numbers can differ on the same page. | Open, needs approval: fixing the RPC means a new migration. Existing migration SQL was not touched. |
| 6 | The four role homes (accountant, leasing, maintenance, support) are reachable for sub-managers at `/` and for managers by URL, but not from any menu. | By design for now; noted. |
| 7 | Sub-managers with `view_invoices` see Owner payouts and Approvals in the menu, but the server only returns portfolio money to unrestricted staff. Restricted staff get an error state. | Consistent denial, not a leak. A cleaner fix is to hide the items for restricted staff. |
| 8 | An edge function `seed-demo-data` already exists. Not inspected or changed. | Noted. |
| 9 | Migration `20260909000037` was edited after it had been committed. It was created in this engagement and has never been applied to any database, but it conflicts with the "do not modify existing migration SQL" restriction. | Flagged for your decision. |

## Not audited in this pass

Collections workspace modules beyond those listed in the workflow matrix (payment exceptions, tenant statements, receipts view, deposit accountability), Operations (inspections, assets, safety), maintenance approvals and cost-evidence lifecycle, realtime subscription cleanup, duplicate or unscoped queries across all ~40 panels, currency consistency, date-boundary handling, and inactive lease counting. These need their own pass.

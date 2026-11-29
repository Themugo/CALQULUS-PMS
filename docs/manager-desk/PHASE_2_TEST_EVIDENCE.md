# Phase 2 — Test Evidence

All database evidence is from an isolated local Postgres 16 (not production). It is not a substitute for live evidence.

## Automated
- `npx tsc --noEmit`: clean.
- `npx eslint src/features/dashboard/lib/dashboardStats.ts`: clean.
- `npx vitest run`: 266 files passed, 1 skipped; 2050 tests passed, 2 skipped (2 tests added in `src/test/staffHome.test.ts`). The added tests are static source checks; they do not execute queries.

## Scratch DB runs
- RLS enabled on 236/236 public tables.
- Row visibility per identity (fixture: manager A owns Riverside and Lakeview; restricted sub assigned Riverside; other manager F9 owns nothing). See the property-scope matrix. Other manager saw 0 rows in every table tested.
- Partial payment lifecycle: evidence submit then accept allocated 5,000 to DEMO-2 and set balance_due 15,000, partially_paid.
- `get_manager_client_money` as restricted sub raised "Manager financial access denied". As an unrestricted-flag sub with Riverside only assigned, it returned both properties (D3).
- `get_manager_dashboard_stats` raised `column "manager_id" does not exist` (D1).

## Not tested
Failed M-Pesa callbacks, duplicate notifications, lease expiry/renewal, maintenance assignment and closure, empty/loading UI states, responsive layouts, realtime behaviour, unauthorized staff roles other than the fixtures. Behavioural component tests for these were not written, so those areas have no runtime evidence.

## 2026-11-27 additions
- Scratch: 042 RPC returned revenue_mtd 25000 (cash); other manager calling for A's stats got 'Unauthorized: Manager ID mismatch'; 043 trigger filled property_id on insert; maintenance policy: first test missed it; 2026-11-28 test reproduced a cross-manager leak (see migration 045).
- Browser: Playwright (Chromium) at 1440, 1024, 768 and 390 px against a production build pointed at a local dummy URL with all backend calls mocked. Routes: /, /properties, /tenants, /payouts, /approvals, /maintenance. Result after the approvals fix: 0 horizontal overflows, 0 error screens. Before the fix /approvals crashed on a partial RPC payload and /maintenance showed the error screen right after it (possibly a stuck error boundary; not isolated).
- Limits: mock data is empty, so this says nothing about populated tables, dialogs, keyboard operation, permission-denied screens or the sub-manager view. No real login or live Supabase was used.

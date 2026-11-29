# Manager dashboard test report

Run on 2026-11-24 in the build sandbox.

## Automated results

| Check | Result |
|---|---|
| TypeScript (`tsc --noEmit -p tsconfig.app.json`) | No errors |
| ESLint on dashboard and navigation folders | No errors, no warnings after moving one hook to its own file |
| Vitest, full suite | 266 files passed, 1 skipped; 2,048 tests passed, 2 skipped. No tests were deleted or weakened; new assertions were added |
| Production build (`vite build`) | Completes |

New tests cover: failed queries never become zero, approvals in the attention queue, Reports permission parity, owner payouts and approvals routes, role-home routing, manager governance functions, payout cap.

## Database scenarios (local scratch Postgres 16, all 292 migrations replayed, never the live project)

| Scenario | Result |
|---|---|
| Sub-manager applies an adjustment directly | Denied |
| Sub-manager requests a write-off; duplicate request | Accepted; duplicate refused |
| Sub-manager decides the request | Denied |
| Owner approves the request | Invoice balance reduced |
| Sub-manager submits payment evidence; without reference or proof | Accepted; refused |
| Sub-manager reviews evidence | Denied |
| Owner accepts evidence | Invoice cleared, receipt call succeeded |
| Today strip on seeded data | Collected 20,000; overdue 60,000; held 18,000; fee 2,000; vacant 2 |
| Owner-collected property | Held 0; fee shown as due from owner |
| Ageing on seeded invoices (10, 45, 100 days) | One invoice each in 1-30, 31-60 and 90+ |
| Payout: over-request, gross-of-fee, owner-collected | All refused |
| Payout request, approve, mark paid | Held for owners fell from 4,500 to 0 and waiting from 1 to 0 |

## Not tested

The scenarios the specification lists that need a running app or live data were not run: new manager with no property, single and multi-property managers, restricted and finance-restricted sub-managers through the UI, query-failure rendering in a browser, realtime refresh, currency change, mobile navigation, and the six viewport widths. Direct unauthorized route access is covered only by the existing static tests of `ProtectedRoute` and the new database denials above, not by a live attempt. Row-level security on pre-existing tables was not re-tested.

## Unresolved blockers and decisions for you

1. Approve a new migration if the collected-rent figure should include partial payments.
2. Decide on the header property scope selector and whether workspaces become routes.
3. Decide whether the earlier edit to migration 037 is acceptable (it was never applied anywhere).
4. Supabase CLI login failed earlier (`Resource has been removed`); migrations and the statement function are not on the live project.
5. A browser pass with real data, using the demo seed and checklist already in `docs/engineering`.

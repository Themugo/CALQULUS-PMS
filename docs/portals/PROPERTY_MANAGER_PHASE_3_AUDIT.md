# Property Manager Portal — Phase 3 Source Audit

## Existing state

The manager portal uses `ManagerLayout` and the operational dashboard in `src/features/dashboard/pages/Dashboard.tsx`. The dashboard includes manager activation, scoped statistics, command-center tabs, collections, occupancy, operations, financial controls, analytics, work queues, maintenance and property overview components. `ManagerOperatingSummary` reads active management mandates and distinguishes owner-controlled financial authority from delegated manager permissions.

## Implemented changes

The manager's existing `PortalDeskShell` receives the portal-specific identity from `PortalIdentityProvider`. The shared selected-navigation treatment was corrected to use the active portal accent token; the manager's approved garnet identity is therefore reflected in the selected state. No manager query or calculation was changed.

## Files inspected / modified

Inspected: `src/features/dashboard/pages/Dashboard.tsx`, `src/shared/hooks/useManagerScope.ts`, `src/features/dashboard/lib/dashboardStats.ts`, `src/features/manager/components/ManagerOperatingSummary.tsx`, `src/features/manager/components/ManagerLayout.tsx`. Shared modification: `src/shared/components/layout/PortalDeskShell.tsx`.

## Data sources and workflows

Dashboard statistics use `fetchManagerDashboardStats` with manager ID and any submanager assigned-property scope. The manager workflow routes for properties, tenants, leases, billing, maintenance, reports and management controls remain intact.

## Security, responsive and accessibility

Submanager scope is represented in `useManagerScope` and passed to the dashboard stats fetcher. Server-side enforcement must still be confirmed by live RLS/API tests. Shared shell keyboard and mobile behaviours remain unchanged apart from the selected accent.

## Outstanding issues

Verify assigned-property access using two manager accounts and a restricted submanager account; run live property, tenant, rent and maintenance journeys; confirm owner-control mandates block actions the manager has not been delegated.

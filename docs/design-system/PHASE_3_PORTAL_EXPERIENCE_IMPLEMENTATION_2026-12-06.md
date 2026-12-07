# CALQULUS PMS — Phase 3 Portal Experience Implementation

**Date:** 6 December 2026  
**Baseline:** `CALQULUS-PMS-PHASE-2-SHARED-WORKSPACE-IMPLEMENTED-FULL-PROJECT-20261206.zip`  
**Scope:** Five portal source audits, portal identity consistency refinement, regression guard and certification record.

## Executive summary

Phase 3 reviewed the actual Agency, Property Manager, Landlord, Tenant and Platform Admin implementations. The project already contained substantial operational dashboards, feature routes, data hooks, role-aware layouts, financial views, maintenance and tenant workflows. Replacing these with new static dashboards would have duplicated business logic and risked losing working workflows. The implementation therefore preserves the existing feature architecture and makes a focused cross-portal identity correction in the shared workspace shell.

### Implemented changes

- Shared navy sidebar active navigation now uses the active portal's approved `--portal-accent` rather than a hard-coded teal gradient. This allows Agency, Property Manager, Landlord, Tenant and Platform Admin to retain their distinct approved identities in the selected navigation state.
- Agency and Tenant sidebar support actions now derive their border and surface treatment from the portal accent rather than hard-coded teal.
- Added five portal audit records and a Phase 3 source contract checker.
- Added `phase3:portal-check` to the project scripts.

### Existing operational experiences retained

- Agency dashboard and portfolio data hook, client/property performance, collection and arrears analysis, operational attention and activity.
- Property Manager command dashboard, scoped statistics, operational summary, collections, occupancy, maintenance and controls.
- Landlord portfolio dashboard, landlord-linked properties, income/collection metrics, payouts, expenses/maintenance visibility and recent events.
- Tenant portal home, tenant-id-scoped records, balances, payment records, lease details, maintenance, notices and payment initiation using the existing payment path.
- Platform Admin dashboard and webhost governance pages under restricted `/webhost` routes with permission-filtered navigation and route guards.

## Source data and authority review

| Portal | Existing data entry point inspected | Scope observed in source |
|---|---|---|
| Agency | `src/features/agency/lib/useAgencyPortfolio.ts` | Authenticated agency invokes `get_agency_portfolio_snapshot`; the RPC is the source for agency portfolio records. Server-side RPC/RLS behaviour requires live environment verification. |
| Property Manager | `src/features/dashboard/pages/Dashboard.tsx`, `src/shared/hooks/useManagerScope.ts`, `src/features/dashboard/lib/dashboardStats.ts` | Manager ID and submanager assigned-property scope are passed into dashboard statistics. Server-side RLS still requires live verification. |
| Landlord | `src/features/landlord/hooks/useLandlordPortfolio.ts` | Property links are selected by `landlord_user_id = authenticated user id`; property/unit records are then restricted to linked property IDs. |
| Tenant | `src/features/tenant-portal/pages/TenantPortal.tsx` | Queries are keyed and filtered by the authenticated role's `tenant_id`; tenant isolation still depends on server-side RLS and policies. |
| Platform Admin | `src/features/webhost/components/WebhostLayout.tsx`, `src/app/routes.ts`, `src/features/auth/AuthContext.tsx` | `/webhost` role routes, route-level permission metadata and permission-filtered navigation remain in place. Navigation visibility is not treated as the security boundary. |

## Security and financial integrity

No database schema, RLS policy, payment provider, payment mutation, financial calculation, authentication flow or authorization rule was changed in this phase. No real payment or payout was initiated. The source review identifies the relevant scope boundaries but does not constitute a live database/RLS penetration test. The Agency portfolio snapshot's server-side authorization and all production RLS policies require verification in a controlled authenticated environment.

The Landlord dashboard's existing net-share metric is retained as implemented; it is not relabelled as a fully reconciled accounting net income figure. Existing manager and tenant payment paths are unchanged.

## Responsive and accessibility review

The shared shell retains its existing responsive navigation, mobile drawer, skip link, labelled navigation, `aria-current`, focus-visible styling, mobile safe-area handling and content overflow clipping. The portal-specific selected state now uses the portal accent token. No authenticated browser session or viewport automation was available in this execution, so the seven required widths (320, 360, 390, 430, 768, 1366, 1440 px) are **not certified** by this report.

## Validation status

- Input Phase 2 ZIP integrity: PASS.
- Source contract checker: PASS (12/12).
- Existing Phase 2 workspace source check: PASS (9/9).
- Brand identity doctor: PASS.
- Dependency installation: BLOCKED — `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` timed out.
- TypeScript: BLOCKED by incomplete dependency installation; missing React and related type definitions.
- ESLint, Vitest and Vite production build: BLOCKED because the executables were not installed.
- Authenticated browser and responsive tests: NOT RUN.
- Live RLS and production security verification: NOT PERFORMED.
- Live RLS, role boundary, production payment and authenticated workflow testing: not performed.

## Changed files

- `src/shared/components/layout/PortalDeskShell.tsx`
- `src/features/agency/components/AgencyLayout.tsx`
- `src/features/tenant-portal/components/TenantLayout.tsx`
- `package.json`
- `scripts/phase-3-portal-experience-check.mjs`
- `src/test/phase3PortalExperience.test.ts`
- `docs/design-system/PHASE_3_PORTAL_EXPERIENCE_IMPLEMENTATION_2026-12-06.md`
- `docs/portals/AGENCY_PHASE_3_AUDIT.md`
- `docs/portals/PROPERTY_MANAGER_PHASE_3_AUDIT.md`
- `docs/portals/LANDLORD_PHASE_3_AUDIT.md`
- `docs/portals/TENANT_PHASE_3_AUDIT.md`
- `docs/portals/PLATFORM_ADMIN_PHASE_3_AUDIT.md`

## Certification

**PASS WITH LIMITATIONS** — the scoped source changes and documentation are implemented, but full runtime, browser, responsive, authenticated workflow and live security certification remain outstanding. This is not production deployment approval.

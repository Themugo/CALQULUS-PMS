# CALQULUS PMS — Landlord Portal Design Polish Handover

Date: 2026-12-06

## Baseline

Implementation was based on the complete CALQULUS PMS project archive `CALQULUS-PMS-AGENCY-DASHBOARD-POLISHED-FULL-PROJECT-20261206.zip`. The source archive was retained unchanged; work was performed in a separate extracted project directory.

## Source audit

Inspected the landlord feature source, including:

- `src/features/landlord/pages/LandlordDashboard.tsx`
- `src/features/landlord/pages/LandlordPortfolio.tsx`
- `src/features/landlord/components/LandlordLayout.tsx`
- `src/features/landlord/hooks/useLandlordPortfolio.ts`
- `src/features/landlord/hooks/useLandlordPayouts.ts`
- `src/features/landlord/lib/landlordPaths.ts`
- `src/features/landlord/lib/portfolioMetrics.ts`
- `src/shared/navigation/portalNavigation.ts`
- `src/shared/components/layout/PortalDeskShell.tsx`
- Existing landlord design, routing, authentication, and isolation tests.

## Implemented design improvements

Updated `src/features/landlord/pages/LandlordDashboard.tsx`:

1. Added an owner portfolio snapshot for linked properties, total units, occupied units, and vacant units.
2. Added a dedicated `Needs your attention` panel using the existing `buildAttentionItems` calculation and its existing landlord-authorised destinations.
3. Added a quick-actions panel linked to existing Statements, Portfolio, Maintenance, Documents, and Management routes.
4. Clarified the income chart description so collected rent and estimated net owner share are not conflated.
5. Preserved the existing investment overview, KPI calculations, income trend hook, portfolio health, strongest-property insight, property cards, recent activity, empty state, privacy note, and payout request dialog.
6. Added loading and empty-state handling to the new sections.

Updated `src/test/landlordPortalRedesign.test.ts` with source-level regression assertions for the portfolio snapshot, attention panel, and existing authorised quick-action destinations.

## Navigation, closing and logout audit

The landlord layout already uses the shared `PortalDeskShell`, passing the existing landlord navigation groups, four-item mobile navigation, authenticated user email, sign-out callback, dashboard home route, and settings route. The shared shell already provides Back/Forward controls and shared account sign-out behaviour. These shared components were deliberately not rewritten for this dashboard-only polish, avoiding unnecessary regressions across Agency, Manager, and Tenant portals.

Temporary dialog dismissal remains handled by the existing Radix Dialog implementation in `LandlordPayoutDialog`. No fake browser-tab closing behaviour was introduced.

## Data and security preservation

- New snapshot figures use the existing `useLandlordPortfolio()` result.
- Attention items use the existing portfolio snapshot and payout request data.
- Quick actions point only to existing landlord routes.
- No static dashboard metrics or sample property records were added.
- No database migrations, production data changes, RLS changes, or deployment actions were performed.
- Existing landlord privacy note and owner-facing information boundaries were preserved.

## Known source-level concerns retained for separate verification

- The portfolio snapshot combines property/unit data with `get_landlord_portfolio_stats`; its reporting-period semantics should be confirmed against the deployed RPC before changing financial labels or formulas.
- `netLandlordShareMTD` is derived from the current collected-rent values and each property's revenue share. Confirm the RPC's date window and whether deductions/fees are represented before treating this as a final payable amount.
- `LandlordLayout` relies on shared shell behaviour for browser history and logout. Those flows need authenticated browser verification, not just source inspection.
- Upcoming lease and maintenance calendar cards were not fabricated; the dashboard retains only verified owner-visible attention data currently available to its hook.

## Verification status

- Source-level implementation assertions: executed separately during packaging.
- Existing Vitest suite: not run; dependency installation timed out.
- TypeScript type-check: not run.
- ESLint: not run.
- Production build: not run.
- Authenticated browser tests: not run.
- Production RLS/RPC verification: not run.
- Deployment: not performed.

The environment provides Node `v22.16.0`; package engine warnings indicate the project dependencies require a newer Node version (including `jsdom` requiring `^22.22.2 || ^24.15.0 || >=26.0.0`). `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` did not complete before timeout. Therefore this artifact is a source implementation handover, not a runtime or production certification.

## Files changed

- `src/features/landlord/pages/LandlordDashboard.tsx`
- `src/test/landlordPortalRedesign.test.ts`
- `docs/landlord-portal/LANDLORD_PORTAL_DESIGN_POLISH_IMPLEMENTATION_HANDOVER.md`

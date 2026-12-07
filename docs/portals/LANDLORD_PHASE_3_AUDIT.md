# Landlord Portal — Phase 3 Source Audit

## Existing state

The Landlord portal has a dedicated `LandlordLayout` and `LandlordDashboard`, portfolio and income-trend hooks, payout retrieval, attention items, property performance, collection rate, recent events and payout dialog. The dashboard separates collected rent, expected rent, arrears, occupancy and the landlord's calculated share.

## Implemented changes

The shared selected-navigation state now uses the active Landlord accent token (premium blue) rather than a fixed teal treatment. Existing portfolio, payout and financial logic was preserved.

## Files inspected / modified

Inspected: `src/features/landlord/pages/LandlordDashboard.tsx`, `src/features/landlord/hooks/useLandlordPortfolio.ts`, `src/features/landlord/hooks/useLandlordOps.ts`, `src/features/landlord/hooks/useLandlordPayouts.ts`, `src/features/landlord/components/LandlordLayout.tsx`. Shared modification: `src/shared/components/layout/PortalDeskShell.tsx`.

## Data sources and workflows

The portfolio hook starts from `property_landlords` filtered by the authenticated landlord user ID and scopes property/unit reads to the linked property IDs. Financial summary data is obtained from `get_landlord_portfolio_stats`; payout visibility uses the existing payout hook. Existing statements, expenses, maintenance, manager and approval routes remain in place.

## Security, responsive and accessibility

The source-level ownership filter is visible in the hook. Production RLS and RPC authorization must be verified independently. The dashboard labels net landlord share as the share after revenue split; it must not be treated as audited accounting net income. Shared shell mobile and keyboard support remains.

## Outstanding issues

Validate cross-landlord isolation and payout permissions in a controlled environment; reconcile sample periods against statements and the ledger; run browser tests at all required widths.

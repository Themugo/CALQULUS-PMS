# Agency Portal — Phase 3 Source Audit

## Existing state

The Agency portal has a dedicated `AgencyLayout` and `AgencyDashboard`. The dashboard uses `useAgencyPortfolio`, Agency-specific route constants, client/property navigation, financial summaries, arrears ageing, money-flow visualization, operational attention and activity components. The portfolio hook obtains its snapshot through `get_agency_portfolio_snapshot` and derives property/client summaries from the returned records.

## Implemented changes

The Agency support action now uses the active Agency portal accent for its border, surface and hover treatment. The shared selected-navigation state is also portal-accent driven. Existing dashboard workflows and financial calculations were retained.

## Files inspected / modified

Inspected: `src/features/agency/pages/AgencyDashboard.tsx`, `src/features/agency/lib/useAgencyPortfolio.ts`, `src/features/agency/components/AgencyLayout.tsx`, `src/shared/navigation/portalNavigation.ts`. Modified: `src/features/agency/components/AgencyLayout.tsx` and shared `PortalDeskShell`.

## Data sources and workflows

Agency data is sourced from the authenticated `get_agency_portfolio_snapshot` RPC. Existing client, portfolio, billing, arrears, leases, maintenance and activity routes remain in place. The server-side RPC authorization and live agency workflow were not exercised in this environment.

## Security, responsive and accessibility

The dashboard continues to rely on the authenticated agency session and server-side RPC boundary. The shell retains labelled navigation, active-page semantics, keyboard focus styling and mobile navigation. Live RLS and browser viewport checks remain outstanding.

## Outstanding issues

Verify the snapshot RPC's authorization against a non-agency user and two distinct agency accounts; run authenticated browser journeys and mobile viewport checks; verify financial totals against source invoices and a controlled period close.

# Agency Dashboard Design Polish — Implementation Handover

Date: 2026-12-06

## Baseline and scope

Implemented against `CALQULUS-PMS-MANAGER-DASHBOARD-POLISHED-FULL-PROJECT-20261206.zip` (2,288 entries; source archive integrity verified before extraction). The original archive was not modified.

This change is a source-level Agency dashboard and shell polish. It does not deploy the application, change production data, apply migrations, or alter financial calculations.

## Changes made

- Applied the shared navy sidebar treatment to the Agency shell, matching the CALQULUS Agency visual reference.
- Added a compact Agency support panel in the sidebar, routed to existing Agency settings rather than inventing a support endpoint.
- Kept the existing Agency navigation groups and existing mobile destinations (Home, Clients, Portfolio, Money); remaining destinations remain available through the shared More navigation drawer.
- Added a responsive Agency command-centre greeting, current date, and refresh action wired to the existing portfolio query's `refetch`.
- Added six accessible in-page workspace shortcuts: Overview, Financials, Properties, Operations, Clients, and Activity. These are anchor destinations within the existing dashboard, not fabricated application routes.
- Added stable section anchors for performance, snapshot, attention, client, property, and activity areas.
- Preserved existing portfolio queries, client/property tables, collection trend, arrears components, activity log, action routes, auth guards, and existing sign-out callback.
- Kept the shared shell's existing React Router Back/Forward controls and Escape-to-close mobile navigation behaviour.

## Navigation and dismissal

- Sidebar links continue to use React Router `Link` destinations from the existing Agency navigation registry.
- Workspace shortcuts scroll to actual dashboard sections; they do not create fake pages or pollute browser history with synthetic routes.
- Shared Back/Forward controls continue to use React Router history index state.
- The mobile drawer retains backdrop dismissal and Escape-key dismissal.
- Existing modal/drawer components retain their own close and unsaved-change behaviour; this patch does not globally rewrite unrelated dialogs.
- Sign out remains connected to `AuthContext.signOut`, which calls Supabase sign-out, clears query cache and offline user cache, and clears authenticated user state. Protected Agency route guarding remains in `AgencyLayout`.

## Data and security safeguards

- All dashboard figures remain sourced from existing `useAgencyPortfolio` and existing maintenance query.
- Screenshot figures/property names were not copied into the application.
- No schema, migration, RLS policy, financial formula, or production record was changed.
- Existing role guard continues to require an Agency role (except configured development access).

## Known issue requiring separate verification

The existing dashboard's open-maintenance query filters `maintenance_requests.manager_id` by the signed-in user. This may not represent all properties in an Agency's portfolio when multiple managers or delegated users exist. The correct Agency-wide relationship cannot safely be inferred from the frontend source alone. Verify the table relationships, RLS policies, and Agency membership model before changing this query. Do not broaden it by removing the manager filter.

## Validation status

- Baseline ZIP: archive integrity passed before extraction.
- Source-level assertions: 13/13 passed (navy shell, support, logout wiring, workspace anchors, refresh action, history controls, and Escape dismissal).
- TypeScript, lint, Vitest, production build, and authenticated browser tests: not yet run because dependencies were not installed in the available workspace at the time of implementation.
- Production/staging verification: not performed.

## Deployment

No deployment was performed. Run the project's supported Node version, install dependencies, execute typecheck/lint/tests/build, then perform authenticated Agency browser tests at 360px, 390px, tablet, and desktop before considering release.

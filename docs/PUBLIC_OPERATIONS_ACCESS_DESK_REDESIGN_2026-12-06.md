# CALQULUS PMS — Public Operations Access Desk Redesign

**Date:** 6 December 2026  
**Scope:** Public home route (`/`), public header, public footer, mobile public navigation and landing-page regression tests.

## Objective

Replace the marketing-first homepage composition with an operational public access desk. The public page is now intended to help existing users reach their assigned workspace, prospective teams request access, and visitors browse published property listings.

## Implemented changes

- Replaced the rotating photographic hero and floating promotional cards with a compact operational header panel.
- Made role-based workspace access the primary content: Agency, Property Manager, Landlord and Tenant.
- Added a connected property operations module directory covering property register, portfolio workflows, billing/payments, maintenance, lease administration and reports/activity.
- Retained the public property directory and category navigation.
- Promoted public property search into a dedicated right-hand panel on desktop and a responsive content block on mobile.
- Added clear access/privacy information and request-access/sign-in actions.
- Changed the public header from marketing navigation and slogans to Access desk, Property directory, Plans, Privacy and Sign in.
- Changed the footer from newsletter/social promotion to concise operational links, property directory, access and legal pages.
- Renamed the mobile navigation destination from Portals to Workspaces.
- Added regression assertions for workspace destinations, operational modules, public search, and the absence of promotional carousel/newsletter content.

## Data and security boundaries

- No live platform statistics or uptime claims are displayed on the public page.
- No private organization, property portfolio, tenant, billing or maintenance records are queried for this landing page.
- Portal cards use the existing configured public portal destinations.
- Public property search continues to use the existing public discovery route and query flow.
- Access requests and sign-in use the existing routes.
- Existing public site configuration and Admin Public Site Studio data contracts remain in place; the new operational composition uses the configured portal list, property categories, search settings and brand identity.

## Deliberate limitations

- The six module cards are navigation entry points and capability descriptions, not live operational counters.
- Authenticated workflows still require sign-in and backend authorization.
- The page does not claim live infrastructure health, active tenant totals, payment success rates, or platform-wide operational status.
- The Pricing route remains available as supporting information but is no longer the homepage's main conversion focus.

## Verification status

Source inspection and targeted test updates completed. Runtime Vitest, TypeScript, lint and production build must be run in an environment with the project's supported Node version and dependencies installed. No production data, migrations or deployment configuration were changed.

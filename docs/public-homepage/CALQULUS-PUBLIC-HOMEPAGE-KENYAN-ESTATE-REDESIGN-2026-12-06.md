# CALQULUS PMS — Kenyan Estate Homepage Implementation

**Date:** 6 December 2026  
**Baseline:** `CALQULUS-PMS-PUBLIC-OPERATIONS-ACCESS-DESK-POLISHED-FULL-PROJECT-20261206.zip`  
**Scope:** Public homepage, header, mobile navigation, footer, portal entry cards, local hero imagery, and public landing regression tests.

## Design outcome

The public homepage is now a compact, premium property-operations gateway with a Kenya-focused visual identity. It is not a property advertising or vacant-listing discovery page.

### Hero
- Uses a locally bundled, generated estate photograph named **Ridgeview Estate, Nairobi**.
- Uses a navy overlay and CALQULUS teal accent with a concise operational headline.
- Shows an illustrative product preview with workflow labels only; no fabricated portfolio counts, rent figures, occupancy metrics, uptime claims or customer records.
- Primary action scrolls directly to workspace access; secondary action opens the existing pricing page.
- Ridgeview Estate is a visual concept name for the hero, not a claim that the pictured estate is a real CALQULUS customer or managed property.

### Direct workspace access
Four enabled workspace cards remain driven by the existing public-site portal configuration and link directly to the existing configured destinations:

| Workspace | Existing destination | Public visual identity |
|---|---|---|
| Agency | `/agency/login` | Teal; commercial portfolio imagery |
| Property Manager | `/auth` | Blue; office and managed-building imagery |
| Landlord | `/landlord/login` | Amber; residential property imagery |
| Tenant | `/tenant/login` | Violet; residential living imagery |

The cards use the existing configured portal links rather than inventing new authentication routes. Each entire card is keyboard accessible and has a descriptive accessible name.

### Core operations strip
The page summarizes existing product work areas: properties and units; tenants and leases; billing and payments; maintenance and service; payouts and approvals; reports and audit trail. These are informational capability labels, not public shortcuts into protected records.

### Navigation and public shell
- Header: Overview, Workspaces, Plans, Support, Sign in and Request access.
- Mobile bottom navigation: Home, Workspaces, Plans, Sign in and Request.
- Footer: Plans, Support, Privacy and Terms.
- The public homepage no longer renders property search, property directory cards, browse-listings actions, featured vacant-property cards, or property-discovery navigation.
- Existing property discovery routes are not deleted; they are simply not promoted or rendered on this homepage.
- Super Admin remains outside public customer portal cards and continues to use protected WebHost administration routes.

## Data, security and workflow safeguards
- Portal destinations reuse `PUBLIC_ROUTES` and the existing public-site portal configuration.
- Authentication and role authorization implementations are unchanged.
- No private portfolio, tenant, payment or landlord records are queried by the public homepage.
- No database schema, RLS policy, migration, production data, payment integration or deployment configuration was changed.
- The operations strip does not imply unauthenticated access to protected workflows.

## Changed files
- `src/features/marketing/PublicLandingPage.tsx`
- `src/features/marketing/components/PublicHeader.tsx`
- `src/features/marketing/components/PublicFooter.tsx`
- `src/features/marketing/components/MobileAppChrome.tsx`
- `src/test/publicLanding.test.tsx`
- `src/assets/marketing/ridgeview-estate-nairobi-hero.webp`

## Verification

| Check | Result |
|---|---|
| Baseline archive integrity | Passed before editing |
| Changed TS/TSX syntax transpilation | Passed |
| Targeted Vitest | Not run — dependency installation timed out and Vitest is unavailable |
| Full TypeScript typecheck | Blocked — incomplete dependency installation; type definition packages missing |
| ESLint | Not run — dependencies unavailable |
| Production build | Not run — dependencies unavailable |
| Authenticated browser journeys | Not run |
| Production deployment | Not performed |

Environment note: this environment runs Node `v22.16.0`, below the project's current dependency engine requirements (including jsdom and undici). `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` timed out after 120 seconds. No successful runtime certification is claimed.

## Release recommendation

The source implementation and targeted regression assertions are updated. Before production release, install dependencies using Node `22.22.2` or newer, run the targeted public landing test, typecheck, lint and production build, then browser-test the home, plans, four portal sign-in destinations, request-access flow, mobile navigation and keyboard focus at 320, 360, 390, 430, 768, 1024, 1280 and 1440+ widths.

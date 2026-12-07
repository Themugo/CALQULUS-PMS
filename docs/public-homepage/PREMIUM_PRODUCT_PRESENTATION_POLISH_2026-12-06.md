# CALQULUS Public Homepage — Premium Product Presentation Polish

Date: 2026-12-06

## Scope

Polished the public homepage hero product presentation and the four public workspace access cards. This is a focused visual refinement; it does not change authentication, route constants, public pricing, portal authorization, or backend workflows.

## Changes

- Replaced the sparse floating dashboard placeholder with a detailed responsive laptop presentation: branded application frame, role-neutral workspace navigation, property/tenancy/collections modules, portfolio activity visualization, and a work queue.
- Replaced the decorative blank phone with a matching mobile workspace preview showing property, payment, request, and statement entry points.
- Kept all preview content explicitly illustrative and avoided invented operational totals, balances, tenant counts, or revenue figures.
- Made the device presentation visible at mobile and desktop widths rather than hiding it below the large breakpoint.
- Strengthened portal imagery/context: Agency uses the Nairobi estate hero, Property Manager uses apartment-block imagery, Landlord uses urban apartment imagery, and Tenant uses the residential-living visual already in the project.
- Preserved the four direct portal sign-in links, their separate accent identities, the public header, plans route, and the existing homepage sections.
- Kept Platform Admin outside public portal access.
- Added a regression test for the laptop/phone preview content and absence of the previous placeholder label.

## Verification

- Source-level assertions: passed for Ridgeview Estate identity, laptop and phone preview content, four distinct portal contexts, removal of the old placeholder label, and absence of a public Platform Admin entry.
- Existing public landing regression tests were updated but not executed in this environment.
- Full TypeScript, lint, Vite production build, and browser tests were not run: dependencies are not installed in this working copy, and the available Node runtime is v22.16.0, below the project's previously specified v22.22.2 minimum.
- No production deployment, authentication, billing, tenant, landlord, manager, agency, or admin workflow was modified or certified by this visual-only change.

## Files changed

- `src/features/marketing/PublicLandingPage.tsx`
- `src/test/publicLanding.test.tsx`
- `docs/public-homepage/PREMIUM_PRODUCT_PRESENTATION_POLISH_2026-12-06.md`

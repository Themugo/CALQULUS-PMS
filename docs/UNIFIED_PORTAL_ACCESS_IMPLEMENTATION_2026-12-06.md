# CALQULUS PMS — Unified Portal Access Implementation

**Date:** 6 December 2026  
**Scope:** Unified Portal Access and five portal identity defaults. The approved public homepage composition and its operational content were intentionally left unchanged.

## Executive summary

Implemented a compact, responsive five-workspace access page. It now exposes Agency, Property Manager, Landlord, Tenant, and Platform Admin through direct links to the routes already defined by the application. No login service, Supabase call, session mechanism, role check, protected route, database schema, or dashboard workflow was replaced.

## Source audit findings

- `src/features/marketing/PortalAccessPage.tsx` previously rendered four cards only.
- The canonical product identity registry already defined five portals in `src/core/product/portals.ts`.
- The Platform Admin login route already existed as `/webhost/login` and was handled by `WebhostAuth`.
- The public site configuration intentionally defined four customer-facing portal cards. Platform Admin is now added as a fixed first-party restricted card rather than being added to editable marketing configuration.
- The original portal identity accents were inconsistent with the approved direction: Manager blue, Landlord green, Agency blue, Tenant cyan, Platform Admin cyan.
- Portal identity colours are persisted in `platform_portal_identities`; source defaults alone would not update existing persisted rows.

## Implemented changes

### Unified access page

- Replaced the four-card layout with five cards in a balanced responsive grid: one column on narrow mobile, two on small screens, three on large tablet, and five across on wide desktop.
- Reduced card image height, text density, and vertical spacing to keep the access page compact.
- Added role-specific concise descriptions, operational capability chips, and explicit entry buttons.
- Added a clearly marked Restricted badge for Platform Admin.
- Added a concise security / role-based access footer strip.
- Kept customer portal descriptions and imagery configurable through Public Site Studio where supplied; Platform Admin remains a fixed first-party route.
- Added a regression test that checks all five cards and exact existing login destinations.

### Approved portal colour identities

| Portal | Colour | Hex |
|---|---|---|
| Agency | Deep Navy | `#102D4D` |
| Property Manager | Garnet / Maroon | `#8B2342` |
| Landlord | Premium Blue | `#1769D2` |
| Tenant | Teal | `#0D9488` |
| Platform Admin / Super Admin | Premium Purple | `#7043B8` |

- Updated canonical portal accent tokens.
- Updated CSS portal accent variables and landlord selector so the landlord workspace no longer inherits semantic emerald.
- Updated the manager, landlord, and tenant login chrome accent constants.
- Updated WebHost / Platform Admin surface accents to purple.
- Updated homepage role-strip accents to match the approved four public stakeholder identities; the homepage composition itself was not redesigned.
- Added a forward migration to update persisted `platform_portal_identities.primary_hex` values while retaining Brand Studio editability.

## Existing authentication and routes preserved

| Portal | Existing route | Existing implementation |
|---|---|---|
| Agency | `/agency/login` | `AgencyAuth` |
| Property Manager | `/auth` | `Auth` |
| Landlord | `/landlord/login` | `LandlordPortalAuth` |
| Tenant | `/tenant/login` | `TenantAuth` |
| Platform Admin | `/webhost/login` | `WebhostAuth` |

The implementation uses links to these existing routes. It does not add mock login forms, credentials, OAuth providers, or role bypasses.

## Files changed

- `src/features/marketing/PortalAccessPage.tsx`
- `src/features/marketing/publicConfig.ts`
- `src/features/marketing/publicSiteConfig.ts`
- `src/shared/theme/tokens.ts`
- `src/index.css`
- `src/features/auth/components/ManagerPortalChrome.tsx`
- `src/features/auth/components/LandlordPortalChrome.tsx`
- `src/features/auth/components/TenantPortalChrome.tsx`
- `src/features/webhost/lib/webhostPaths.ts`
- `src/test/unifiedPortalAccess.test.tsx` (new)
- `src/test/agencyAuthShell.test.tsx`
- `src/test/managerAuthShell.test.tsx`
- `src/test/landlordAuthShell.test.tsx`
- `src/test/tenantAuthShell.test.tsx`
- `src/test/adminDesk.test.ts`
- `src/test/agencyOnboarding.test.ts`
- `src/test/designTokens.test.ts`
- `src/test/calqulusIdentityRefinement.test.ts`
- `src/test/calqulusBrandIdentity.test.ts`
- `src/test/portalEntryVisualContract.test.ts`
- `supabase/migrations/20261206000001_calqulus_five_portal_identity_refresh.sql` (new)
- `docs/UNIFIED_PORTAL_ACCESS_IMPLEMENTATION_2026-12-06.md` (new)

## Verification and limitations

- Source-level route inspection confirms the five destinations already exist in the application route table.
- Static contract checks were added for the five card destinations and portal identity tokens.
- `npm ci --ignore-scripts --prefer-offline` was attempted but did not complete within the execution window. The environment is Node `v22.16.0`; installed dependency engine declarations include `jsdom` requiring Node `^22.22.2 || ^24.15.0 || >=26.0.0` and `undici` requiring Node `>=22.19.0`.
- Because dependencies were not installed successfully, Vitest, TypeScript, ESLint, production build, and browser tests could not be run. They are **not certified as passing**.
- The new Supabase migration has been added to source but was **not applied to any database**. Existing persisted portal identity rows will retain their previous colours until the migration is applied through the normal reviewed migration process.
- No production deployment, live sign-in, OAuth callback, password reset, session-expiry, or authenticated role-isolation test was performed.
- The approved homepage hero and overall homepage section composition were not intentionally changed.

## Recommended next verification

1. Use Node `22.22.2` or newer compatible with the project dependency engines.
2. Run `npm ci`, `npm run typecheck`, `npm run lint`, and the focused portal/auth tests.
3. Run the full test suite and production build.
4. Review and apply the new portal identity migration in the approved environment.
5. Test each route with real test accounts for login success/failure, password reset, Google sign-in where supported, role redirect, cross-role rejection, logout, and session expiry.
6. Capture desktop and mobile browser evidence at 320, 360, 390, 430, tablet, and desktop widths.

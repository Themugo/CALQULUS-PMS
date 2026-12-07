# CALQULUS PMS — Phase 1 Global Identity Audit & Certification

**Date:** 6 December 2026  
**Baseline:** `CALQULUS-PMS-PLATFORM-ADMIN-LOGIN-PREMIUM-IMPLEMENTED-FULL-PROJECT-20261206.zip`  
**Scope:** Global design tokens, portal identity fallbacks, runtime identity application, typography foundation, public portal-access visibility and design-system documentation.

## Audit findings

1. The TypeScript portal identity catalog already contained the five approved portal identities and matching default identity objects.
2. CSS runtime fallback values were inconsistent with that catalog: Landlord fell back to emerald, Agency could fall back to generic CALQULUS blue/cyan, and Platform Admin could fall back to cyan. These could cause a wrong portal colour before runtime identity values were applied or when a configured value was rejected.
3. The shared `@theme` font-sans variable used system UI while the local font-face declarations and design-system direction use self-hosted Outfit. This meant the body font token did not consistently select Outfit.
4. The portal identity provider applied document theme variables in a passive effect. The identity could briefly paint with the previous/default theme after a route change.
5. Public portal access included a Platform Admin card even though Platform Admin is meant to use a restricted internal URL. The public access heading also described five public workspaces.
6. The existing `ENTERPRISE_DESIGN_SYSTEM.md` described a retired indigo/emerald/orange design language and contradicted the current CALQULUS blue/navy/mist palette.
7. Existing `brand:doctor` checks the approved logo lockups, canonical brand values and retired legacy colours. It passed before and after the Phase 1 edits.

## Implementation completed

- Extended `src/shared/theme/tokens.ts` with semantic status, typography, breakpoint and surface token groups while retaining the existing canonical colour, spacing, radius and shadow exports.
- Updated `src/index.css` to use Outfit as the global sans font and corrected each CSS portal fallback to the approved portal identity value.
- Updated `PortalIdentityProvider` to apply route-resolved identity variables in a layout effect, before the browser paints the route change. Existing query, storage preference and cleanup behaviour remain intact.
- Added `PUBLIC_PORTALS` and `PublicPortalId` to `src/core/product/portals.ts` as the canonical four-item customer-facing portal list.
- Removed Platform Admin from public `PortalAccessPage` cards and changed the public access heading to four workspaces. The `/webhost` and `/webhost/login` routes remain in the internal portal catalog.
- Replaced the contradictory design-system document with the current CALQULUS brand, portal palette, semantic status, typography, runtime identity and accessibility rules.
- Added focused Phase 1 automated tests in `src/test/globalDesignIdentityPhase1.test.ts`.

## Protected areas

No changes were made to `src/features/webhost/pages/AdminDashboard.tsx`, `src/features/webhost/pages/WebhostDashboard.tsx`, the Platform Admin dashboard components, database schema, migrations, RLS policies, authentication business logic, financial calculations, payment processing, or operational workflow modules. The public homepage was not redesigned.

## Verification

- `npm run brand:doctor`: **PASS**.
- Focused Vitest suite: **NOT RUN** — dependency installation did not complete within the available execution window.
- TypeScript typecheck: **NOT RUN** — required project dependencies were unavailable after the interrupted install.
- ESLint: **NOT RUN** — required project dependencies were unavailable.
- Production build: **NOT RUN** — required project dependencies were unavailable.
- Browser/responsive tests: **NOT RUN** — no browser test runtime was installed.

Environment note: the available Node runtime is `v22.16.0`. The lockfile-resolved `jsdom@30.0.1` requires `^22.22.2 || ^24.15.0 || >=26.0.0`, and `undici@8.12.3` requires `>=22.19.0`. `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` timed out and was stopped; partial `node_modules` was removed before packaging. The project `package.json` currently declares `node >=20.0.0`, which is looser than the effective requirements of the resolved development dependencies.

## Changed files

1. `src/shared/theme/tokens.ts` — canonical token groups.
2. `src/index.css` — Outfit font token and portal CSS fallbacks.
3. `src/core/product/PortalIdentityProvider.tsx` — pre-paint runtime identity application.
4. `src/core/product/portals.ts` — canonical public portal list.
5. `src/features/marketing/PortalAccessPage.tsx` — four public workspaces; Platform Admin removed from public cards.
6. `ENTERPRISE_DESIGN_SYSTEM.md` — authoritative global design-system specification.
7. `src/test/globalDesignIdentityPhase1.test.ts` — focused Phase 1 identity tests.
8. `docs/design-system/PHASE_1_GLOBAL_IDENTITY_AUDIT_AND_CERTIFICATION_2026-12-06.md` — audit and verification report.

## Outstanding before Phase 1 can be considered fully certified

Run dependency installation with Node `22.22.2` or newer, then execute focused Vitest, full TypeScript typecheck, ESLint, full test suite and production build. Review responsive behaviour and keyboard focus in a real browser. No production deployment or live backend branding persistence was changed or claimed in this phase.

# CALQULUS PMS — Phase 2 Shared Workspace Audit

**Date:** 6 December 2026  
**Baseline:** `CALQULUS-PMS-PHASE-1-GLOBAL-IDENTITY-IMPLEMENTED-FULL-PROJECT-20261206.zip`

## Executive finding

The Phase 1 source already contains a mature shared workspace implementation. Agency, Property Manager, Landlord, Tenant and Platform Admin layouts all consume `PortalDeskShell`. The project also contains shared page headers, breadcrumbs, navigation, cards, buttons, badges, tables, tabs, dialogs, drawers, alerts, loading, error and empty states. Replacing these systems with a second shell would create unnecessary duplication and regression risk.

Phase 2 therefore formalizes the existing architecture through a canonical public API and consistent portal imports, then tightens mobile navigation state semantics and adds focused regression coverage.

## Existing reusable components

- `src/shared/components/layout/PortalDeskShell.tsx`: shared portal shell, sidebar, top header, mobile bottom navigation, route state, sign-out, page header integration and skip link.
- `src/shared/navigation/portalNavigation.ts`: portal-specific navigation groups and mobile destinations.
- `src/shared/components/layout/PageHeader.tsx` and `BreadcrumbSystem.tsx`: page title and navigation context.
- `src/shared/components/ui/`: reusable cards, tables, forms, buttons, badges, alerts, tabs, dialogs, drawers, skeletons, empty states, loading states and error states.
- `src/shared/theme/tokens.ts`: canonical colour, typography, spacing, surface, breakpoint, radius and shadow tokens.
- `src/core/product/PortalIdentityProvider.tsx`: runtime portal identity.

## Portal adoption map

| Portal | Existing layout | Shared shell | Access control source |
|---|---|---|---|
| Agency | `features/agency/components/AgencyLayout.tsx` | `PortalDeskShell` | Auth role check (`agency`) |
| Property Manager | `features/manager/components/ManagerLayout.tsx` | `PortalDeskShell` | Auth role check (`manager`, `submanager`) |
| Landlord | `features/landlord/components/LandlordLayout.tsx` | `PortalDeskShell` | Auth role check (`landlord`) |
| Tenant | `features/tenant-portal/components/TenantLayout.tsx` | `PortalDeskShell` | Auth role check (`tenant`) |
| Platform Admin | `features/webhost/components/WebhostLayout.tsx` | `PortalDeskShell` | Webhost auth, super-admin and permission checks |

## Existing strengths

- Shared shell is already used by all five portals.
- Navigation permission filtering is supported in the shell and can be pre-filtered by the Platform Admin permission model.
- Active navigation uses `aria-current="page"`.
- Skip-to-main-content link exists.
- Mobile drawer closes on Escape and restores body scroll on close.
- Touch targets are generally at least 44px high.
- Portal-specific navigation and content remain feature-owned.
- Platform Admin retains a separate webhost route and permission-filtered navigation.

## Gaps addressed in Phase 2

1. Portal layouts imported the shared shell through a low-level layout path. A canonical `shared/components/workspace` public API now exposes the shell and established shared primitives.
2. The mobile menu trigger did not expose its expanded state or controlled sidebar relationship. The shared shell now supplies `aria-expanded`, `aria-controls` and a stable sidebar id on both menu entry points.
3. A focused Phase 2 regression suite now checks portal adoption, the canonical API, permission-aware navigation, admin route protection and Phase 1 identity retention.

## Items intentionally not rewritten

- Portal navigation definitions remain separate because each portal has distinct routes and permissions.
- Existing `PortalDeskShell` remains the single shell implementation.
- Existing Radix-based dialog and drawer components remain the interaction primitives.
- Existing dashboard content, metrics, calculations, data fetching, financial workflows, authentication, RLS and database operations remain untouched.

## Risks and verification needs

- Source-level checks do not prove browser rendering or runtime authorization. Authenticated browser tests are still required.
- The existing mobile drawer focus-management behaviour should receive real-browser keyboard verification; this phase adds explicit trigger state semantics but does not replace the established drawer with a new modal primitive.
- Full dependency installation and all test/build checks depend on a compatible Node runtime and successful package installation.

# CALQULUS PMS — Global Design System

**Status:** Phase 1 global identity foundation  
**Source of truth:** `src/shared/theme/tokens.ts` (TypeScript) and the matching CSS custom properties in `src/index.css`.

## 1. Global platform identity

CALQULUS uses a restrained enterprise property-operations identity: CALQULUS Blue for platform actions, Deep Navy for structural chrome, Cyan as a supporting brand accent, Mist/White for working surfaces, and Outfit for the interface typeface. The visual system is light-first, data-led and accessible. Navy is reserved for brand chrome and selected surfaces; it is not a full-page dashboard fill.

| Role | Token | Value | Use |
|---|---|---:|---|
| Primary action | `CALQULUS_COLOR.primary` | `#0074E6` | Global links, actions and focus when no portal theme is active |
| Deep navy | `CALQULUS_COLOR.navyPrimary` | `#0A2540` | Platform identity and structural chrome |
| Supporting cyan | `CALQULUS_COLOR.accent` | `#06B6D4` | Supporting brand accents |
| Mist | `CALQULUS_COLOR.background` | `#F1F5F9` | Application canvas |
| White | `CALQULUS_COLOR.white` | `#FFFFFF` | Cards, dialogs and elevated surfaces |
| Primary text | `CALQULUS_COLOR.textPrimary` | `#0F2942` | Headings and primary content |
| Secondary text | `CALQULUS_COLOR.textSecondary` | `#64748B` | Supporting content |

The approved CALQULUS logo and wordmark assets remain unchanged. Do not redraw, recolour or distort the logo as part of routine theme work.

## 2. Portal identities

The portal identity is distinct from the global platform identity. Each portal has its own primary colour and fallback theme. The portal identity may colour its own login and workspace accents, but must never replace semantic status colours.

| Portal | Canonical key | Primary | Character |
|---|---|---:|---|
| Agency | `agency` | `#102D4D` | Institutional, portfolio-oriented |
| Property Manager | `manager` | `#8B2342` | Operational, confident, premium garnet |
| Landlord | `landlord` | `#1769D2` | Ownership, performance and financial visibility |
| Tenant | `tenant` | `#0D9488` | Residential, approachable and service-oriented |
| Platform Admin | `platform_admin` | `#7043B8` | Governance and platform administration; restricted internal URL |

Platform Admin is not a public portal card. Public portal access exposes Agency, Property Manager, Landlord and Tenant only. Platform Admin remains accessible through its restricted `/webhost` route family.

## 3. Semantic status colours

Status meaning is invariant across every portal:

- Success: `#2F8061` (text `#047857`, surface `#E8FAF3`).
- Warning: `#A66A16` (text `#B45309`, surface `#FFF7E6`).
- Danger: `#B94A48` (text `#B91C1C`, surface `#FEF2F2`).
- Information: `#3B82F6` (text `#1D4ED8`, surface `#EFF6FF`).

Do not use portal identity colours to communicate paid, overdue, failed, pending, warning or informational states. Status must not be conveyed by colour alone; pair it with a label or icon.

## 4. Typography

Outfit is the platform interface typeface and is self-hosted in `public/fonts`. CSS uses `font-display: swap` and a system sans-serif fallback. Keep the Latin and Latin Extended font-face declarations aligned for weights 400, 500, 600 and 700. Numeric and code-oriented content may use the monospace stack defined in `CALQULUS_TYPOGRAPHY`.

Use the shared type scale and line-height tokens rather than introducing portal-specific font families. Financial values should remain tabular and legible at narrow widths.

## 5. Layout and component foundations

- Canvas: Mist; primary surfaces: white; soft surfaces: near-white neutral.
- Borders: neutral slate; use stronger borders only for inputs and meaningful separation.
- Radius: compact controls and cards; reserve full pills for badges and circular controls.
- Shadows: restrained navy-tinted elevation; avoid decorative glow as a default.
- Focus: visible, high-contrast focus ring based on the active portal accent or global primary.
- Disabled controls: visibly muted and non-interactive.
- Responsive breakpoints: `sm 640px`, `md 768px`, `lg 1024px`, `xl 1280px`, `2xl 1536px`.

Shared components should consume semantic tokens. Individual portal dashboards may keep their existing component structure and workflows; Phase 1 does not redesign them.

## 6. Token architecture and runtime resolution

1. `src/shared/theme/tokens.ts` defines canonical platform, portal, semantic, typography, spacing, radius, shadow, breakpoint and surface values.
2. `src/index.css` mirrors the runtime CSS custom properties and maps them to Tailwind theme variables.
3. `CALQULUS_PORTAL_ACCENT` is the canonical default portal palette. CSS portal fallbacks must match it exactly.
4. `PortalIdentityProvider` resolves portal identity from the current route first, then the authenticated role fallback. URL routing remains the active portal source of truth for multi-role users.
5. Database-configured portal identity is validated and falls back to the canonical portal identity when missing or invalid.
6. Derived colour variants are accepted only when the candidate passes the existing contrast and floor checks in `deriveBrandPalette`.
7. Runtime identity variables are applied before paint to avoid a visible default-theme flash. Cleanup removes only variables owned by the provider.
8. Organisation white-label configuration remains separate from platform portal identity and is governed by its existing ownership and sanitisation controls.

The optional neutral/white theme preference is a user preference; it does not rewrite the stored portal identity or the portal's identity stripe.

## 7. Administrative branding controls

Platform-controlled portal identity settings remain in the internal Brand Studio and use the existing persistence RPC, storage bucket, authorisation and audit controls. Do not add client-side-only settings that imply persistence. Custom colours must pass `deriveBrandPalette`; unsafe values must not be published. Platform Admin dashboard design is outside the scope of Phase 1.

## 8. Accessibility and validation

- Validate approved portal colours against the existing WCAG AA contrast helper.
- Keep focus indicators visible for keyboard navigation.
- Keep semantic status colours independent from portal themes.
- Test layouts at 320, 360, 390, 430, tablet and desktop widths.
- Validate theme fallbacks, route resolution, public portal visibility and restricted Platform Admin access with automated tests.

## 9. Change policy

Add new design values to the central token exports and mirror only the runtime values required in CSS. Do not add competing palette constants in feature components. When adding a portal, update the portal catalog, canonical identity, runtime CSS fallback, access-control tests and this document together. Never change authentication, RLS, financial calculations or operational workflow as a side effect of visual token work.

## Shared workspace framework (Phase 2)

Portal application shells must consume the canonical workspace API from `@/shared/components/workspace`. This entry point re-exports the single `PortalDeskShell`, page header, breadcrumbs and existing UI primitives (cards, buttons, badges, tables, tabs, dialogs, drawers, alerts, empty, loading and error states). Do not create a parallel portal shell or duplicate an existing primitive.

Portal-specific navigation groups, routes, permission filtering and business content remain owned by their feature modules. `PortalDeskShell` provides shared presentation and client-side navigation visibility; it is not an authorization boundary. Every protected route and backend operation must continue enforcing its existing authenticated role, permission and tenant-isolation rules. Platform Admin remains on the restricted webhost route and must not be added to public portal access.

Mobile navigation triggers must expose their expanded state and the controlled sidebar relationship. Keep keyboard focus visible, preserve the skip link and maintain touch targets. Validate the shell in a real browser at 320, 360, 390, 430, 768, 1366 and 1440px before release.

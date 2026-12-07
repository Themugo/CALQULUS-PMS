# CALQULUS PMS Tenant Portal Upgrade — Engineering Handover

**Date:** 6 December 2026  
**Source baseline:** `CALQULUS-PMS-full.zip` (2,602 archive entries; 5.5 MB)  
**Working branch:** Not available in supplied archive; no `.git` metadata was included.  
**Production deployment:** Not performed.  
**Database migrations:** None created or executed.

## Executive summary

The tenant portal source has been updated in a separate working copy to align the managed tenant dashboard with the approved CALQULUS design reference. The work also improves independent-tenant evidence privacy and the shared shell's tenant-specific navigation without changing the default behavior of other portals.

This is a source-level implementation checkpoint, **not a production release certification**. Full dependency installation, type-checking, automated tests, production build, browser testing, authenticated workflow testing, and live provider verification could not be completed in this environment.

## Implemented changes

### 1. Managed tenant dashboard

Updated `src/features/tenant-portal/components/TenantHome.tsx`:

- Replaced the constrained single-column dashboard with a responsive layout that stacks on mobile and becomes a two-column desktop composition at the XL breakpoint.
- Added a prominent rent overview with outstanding balance, due date, overdue/due state, payment action, and invoice destination.
- Connected the last confirmed payment panel to the latest paid invoice already fetched by the portal.
- Added property identity, maintenance, tenancy, notices/messages, recent activity, and attention panels.
- Derived attention items only from data already available to the tenant portal: outstanding invoice balance, open maintenance requests, and unread tenant notices.
- Linked visible actions to existing tenant routes.
- Preserved existing `formatCurrency`, payment initiation callback, offline disabling, and data-loading behavior.

The UI does not insert screenshot demonstration names, amounts, dates, or records into production data.

### 2. Tenant navigation and shell

Updated:

- `src/features/tenant-portal/components/TenantLayout.tsx`
- `src/shared/components/layout/PortalDeskShell.tsx`
- `src/features/manager/components/ManagerLayout.tsx`
- `src/features/agency/components/AgencyLayout.tsx`
- `src/features/landlord/components/LandlordLayout.tsx`
- `src/features/webhost/components/WebhostLayout.tsx`
- `src/shared/navigation/portalNavigation.ts`

Changes:

- Tenant desktop navigation now includes Home, Payments, My Tenancy, Maintenance, Receipts, Documents, Inbox, and Profile.
- Tenant mobile navigation uses all five existing configured destinations directly: Home, Bills, Fix, Docs, Me.
- The shared shell retains its existing four-items-plus-More default. Only the tenant layout opts into five direct destinations.
- Added an optional navy sidebar variant and support card slot to the shared shell. These are opt-in and are used only by the tenant layout.
- Corrected the tenant sidebar content offset to begin at `lg`, matching the breakpoint where the sidebar is actually visible. This avoids an unnecessary blank left margin at tablet widths.

### 2A. Global portal logout and Back/Forward navigation

Updated the shared shell and all five authenticated portal layouts:

- Manager, agency, landlord, tenant, and webhost layouts now provide their own dashboard fallback route.
- A persistent Sign out action is available in the shared header on every page using the portal shell, including mobile widths; the existing sidebar Sign out action remains.
- Back and Forward controls are available in the shared header on every page using the portal shell.
- Back uses React Router history when an in-app previous entry exists. When a page is opened directly with no in-app back entry, Back returns to that portal's own dashboard instead of unexpectedly leaving the portal.
- Forward availability is tracked using React Router history positions, rather than comparing the current index with `window.history.length` (which includes unrelated browser entries).
- A new source-level regression test checks all five layouts, sign-out wiring, history controls, and portal-specific fallback routes.

### 3. Dashboard data wiring

Updated `src/features/tenant-portal/pages/TenantPortal.tsx`:

- Passed actual active lease dates, rent, and status into the dashboard.
- Passed the latest paid invoice as the last confirmed payment.
- Passed stable maintenance request identifiers.
- Avoided showing the management status card twice for independent tenants.

No new financial calculations or client-side payment confirmation logic were introduced.

### 4. Independent tenant privacy and workflow hardening

Updated `src/features/tenant-portal/components/OrphanTenantHome.tsx`:

- Independent tenant payment receipts and property condition photos now persist private storage object paths rather than public URLs.
- Existing stored public-style URLs are normalized to object paths for compatibility when they use the known Supabase storage URL patterns.
- Private media is displayed through short-lived signed URLs from the existing private `maintenance-photos` bucket.
- Evidence images are restricted to JPEG, PNG, WebP, and HEIC and limited to 5 MB, matching the bucket's existing storage constraints.
- If the atomic database record operation fails after an upload, the uploaded object is removed as compensating cleanup.
- Failed record queries now throw instead of silently appearing as empty records, and the page displays an error toast.
- Independent tenant presentation now has a distinct navy/teal identity, responsive metric cards, and wrap-safe tabs.
- Independent records remain separate from managed invoices and tenancy records.

**Important:** The storage behavior has been updated in source only. The private bucket policies were inspected in the supplied migrations but were not tested against a live Supabase project.

### 5. Regression tests updated/added

Updated:

- `src/test/tenantPortalPhase7.test.ts`
- `src/test/responsiveCertification.test.ts`
- `src/test/landlordTenantPortalUi.test.tsx`
- `src/test/mobileAppExperience.test.ts`
- `src/test/portalNavigationPhase4.test.ts`

Added:

- `src/test/tenantIndependentEvidenceSecurity.test.ts`
- `src/test/portalGlobalNavigationLogout.test.ts`

The new test file covers private object-path persistence, signed URL display, image validation, and failed-query behavior. These tests were authored but could not be executed because dependencies could not be installed.

## Tenant route inventory observed in source

| Destination | Route | Source page/component | Source-level status |
|---|---|---|---|
| Home | `/portal` | `TenantPortal.tsx`, `TenantHome.tsx` | Dashboard upgraded; runtime unverified |
| Payments | `/portal/payments` | Payment history / `TenantBillsHub` | Existing route and workflow retained; runtime unverified |
| My Tenancy | `/portal/contracts` | `TenantContracts.tsx` | Existing route retained; runtime unverified |
| Maintenance | `/portal/maintenance` | `TenantMaintenance.tsx` | Existing route retained; runtime unverified |
| Receipts | `/portal/receipts` | `TenantReceipts.tsx` | Existing route retained; runtime unverified |
| Documents | `/portal/documents` | `TenantDocuments.tsx` | Existing route retained; runtime unverified |
| Inbox | `/portal/inbox` | `TenantInbox.tsx` | Promoted to desktop navigation; runtime unverified |
| Profile | `/portal/profile` | `TenantProfile.tsx` | Existing route retained; runtime unverified |
| Vacation notices | `/portal/vacation-notices` | `TenantVacationNotices.tsx` | Existing secondary route retained; runtime unverified |
| Independent rental record | `/portal` (mode-dependent) | `OrphanTenantHome.tsx` | Presentation and evidence handling upgraded; runtime unverified |

This route inventory is derived from the supplied repository source. It is not proof that every route or action works against a live backend.

## Verification actually performed

| Check | Result | Evidence / limitation |
|---|---|---|
| Source archive extraction | Passed | 2,602 entries extracted into a separate working directory |
| Changed TypeScript/TSX syntax transpilation | Passed | TypeScript `transpileModule` syntax check passed for all 12 changed/added source and test files |
| Full TypeScript type-check | Blocked | Global `tsc` stopped because installed dependency type definitions are absent |
| `npm ci` | Blocked | Timed out; npm registry requests returned `EAI_AGAIN` |
| Node compatibility | Warning | Environment has Node 22.16.0; locked `jsdom` requires Node `^22.22.2 || ^24.15.0 || >=26.0.0`, and `undici` requires `>=22.19.0` |
| Vitest suite | Not run | Dependency installation incomplete |
| ESLint | Not run | Dependency installation incomplete |
| Vite production build | Not run | Dependency installation incomplete |
| Playwright/browser tests | Not run | No installed dependencies or authenticated browser session |
| Tenant A/B isolation tests | Not run | Requires a configured test backend and separate tenant accounts |
| Live M-Pesa/card payment verification | Not run | No live provider credentials or approved test-provider session |
| Live Supabase storage/RLS verification | Not run | No connected project credentials/session |
| Production deployment | Not performed | Explicitly out of scope for this working-copy change |

### Environment evidence

`npm ci --ignore-scripts --no-audit --no-fund` timed out while fetching packages from the npm registry. The npm log contained `EAI_AGAIN` registry fetch failures. A subsequent `tsc --noEmit -p tsconfig.app.json` could not find dependency type definitions including React, Node, and other packages because installation was incomplete.

## Files changed

- `src/features/tenant-portal/components/TenantHome.tsx`
- `src/features/tenant-portal/components/OrphanTenantHome.tsx`
- `src/features/tenant-portal/components/TenantLayout.tsx`
- `src/features/tenant-portal/pages/TenantPortal.tsx`
- `src/shared/components/layout/PortalDeskShell.tsx`
- `src/shared/navigation/portalNavigation.ts`
- `src/test/tenantPortalPhase7.test.ts`
- `src/test/responsiveCertification.test.ts`
- `src/test/landlordTenantPortalUi.test.tsx`
- `src/test/mobileAppExperience.test.ts`
- `src/test/portalNavigationPhase4.test.ts`
- `src/test/tenantIndependentEvidenceSecurity.test.ts`
- `src/test/portalGlobalNavigationLogout.test.ts`
- `docs/tenant-portal/TENANT_PORTAL_UPGRADE_HANDOVER_2026-12-06.md`
- `docs/tenant-portal/TENANT_PORTAL_WORKFLOW_MATRIX_2026-12-06.md`

## Required next certification steps

1. Use Node 22.22.2 or newer and run `npm ci`.
2. Run `npm run typecheck`, `npm run lint`, `npm run test`, and `npm run build`.
3. Resolve every introduced or pre-existing failing test; do not weaken security tests.
4. Run Playwright at 320, 360, 390, 430, 768, 1024, 1280, 1440, and 1920 pixels.
5. Authenticate as at least two separate tenant accounts and verify tenant isolation for every data-bearing route.
6. Verify M-Pesa and card payment initiation, callbacks, idempotency, pending/failure/reversal states, and receipts using approved test-provider environments.
7. Verify private evidence upload, signed access, expiration, and cross-tenant denial against the actual Supabase project.
8. Run independent-tenant payment, condition-photo, document, repair diary, and invitation/linking journeys.
9. Regress manager, landlord, agency, finance, and maintenance portals because the shared shell and navigation modules were modified.
10. Only after successful evidence collection, prepare a release candidate and separately authorize production deployment.

## Release assessment

**Status: NOT YET CERTIFIED — SOURCE IMPLEMENTATION CHECKPOINT**

The dashboard, navigation, and independent-tenant evidence improvements have been made in the working source. Full type safety, automated tests, browser journeys, live integrations, tenant isolation, and production behavior remain unverified due to the dependency/network/runtime constraints documented above.


## Follow-up implementation — global logout and history navigation

This package also includes the subsequent shared-navigation hardening requested after the original dashboard upgrade. The five authenticated portal layouts now all pass their dashboard fallback destination to `PortalDeskShell`. The shell exposes Sign out in the persistent header and retains the sidebar action. Back/Forward controls are enabled by default across the shared portal shell, use React Router's history position, and provide a portal dashboard fallback for direct-entry pages. Regression source: `src/test/portalGlobalNavigationLogout.test.ts`.

Follow-up syntax checks passed for the shared shell, all five portal layouts, and the new regression test. Static wiring assertions passed for all five roles. Full Vitest, type-check, build and authenticated browser verification remain pending because dependency installation is still blocked by the environment/network limitation described above.

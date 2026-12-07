# Tenant Portal Login — Design Implementation Handover

**Date:** 2026-12-06  
**Scope:** Tenant portal login and account-entry presentation only  
**Baseline:** Latest available complete CALQULUS PMS project archive delivered after the Property Manager and Landlord login work.

## 1. Initial source audit

Reviewed the Tenant login entry and its connected components:

- `src/features/auth/pages/TenantLogin.tsx`
- `src/features/auth/components/TenantPortalChrome.tsx`
- `src/features/auth/components/PortalLoginScreen.tsx`
- `src/features/auth/components/BackendStatusNotice.tsx`
- `src/features/auth/pages/TenantSelfRegister.tsx`
- `src/features/auth/pages/TenantAuth.tsx`
- `src/features/auth/lib/tenantInvitation.ts`
- `src/features/auth/lib/authFlow.ts`
- `src/features/auth/AuthContext.tsx`
- `src/app/routes.ts`
- `src/test/tenantAuthShell.test.tsx` and the existing tenant invitation, verification, and independent-tenant tests.

The existing login already uses the shared portal authentication card and the Tenant-specific shell. It already includes email/password sign-in, Google sign-in, remember-me persistence, password visibility, password recovery, verification-required feedback/resend, service availability feedback, role validation and redirects. The login also completes the server-side `self_register_tenant_atomic` setup for an independently registered tenant after sign-in when required.

The two account-entry paths are distinct and remain distinct:

- `/tenant/invitation` — managed tenant invitation/account-linking flow.
- `/tenant/signup` — independent tenant registration and rental-record flow.

The existing role checks and protected `/portal` destination remain in place.

## 2. Design implementation

- Kept Tenant accent `#0D9488` and administrator-configured identity accent/background overrides.
- Kept the locally bundled residential property image as the fallback when no valid configured image is supplied.
- Replaced the generic “Tenant Portal” hero heading with “Your home. Your records. In one place.”
- Updated supporting copy to describe rent, payments, documents and service requests.
- Retained three capability cards: Payments, Rental Record, and Condition & Repairs.
- Added an explicit Tenant-only compact layout variant to the shared login layout. This reduces hero typography, vertical spacing, feature-card padding, login-card padding and footer spacing for the Tenant portal only.
- Kept the shared authentication component's behaviour and other portal variants intact. Property Manager, Landlord and Agency are not assigned the Tenant layout variant.
- Kept invitation and independent-record entry actions beneath the sign-in controls.

## 3. Files changed

- `src/features/auth/components/PortalLoginScreen.tsx`
- `src/features/auth/components/TenantPortalChrome.tsx`
- `src/test/tenantAuthShell.test.tsx`
- `docs/tenant-portal/TENANT_LOGIN_DESIGN_IMPLEMENTATION_HANDOVER_2026-12-06.md`

No database schema, migration, production environment, authentication provider, or production data was changed.

## 4. Workflows preserved by source inspection

- Email/password authentication through the existing AuthContext.
- Remember-me preference persistence.
- Google OAuth sign-in with Tenant role intent.
- Forgot-password dialog using the existing Tenant recovery variant.
- Unverified-email messaging and resend verification action.
- Backend availability warning based on the existing health check.
- Tenant role verification and role-specific redirects for non-Tenant accounts.
- Independent-tenant bootstrap through the existing `self_register_tenant_atomic` RPC.
- Managed tenant invitation route and existing token validation/account-linking implementation.
- Independent registration route and existing profile/rental-record creation implementation.

These are preservation findings from source inspection, not claims that live authentication against the production backend was exercised in this run.

## 5. Security considerations

- No client-side tenant identity or authorization shortcut was added.
- No private tenant data is rendered on the unauthenticated login page.
- Existing Supabase authentication, server-side RPC, role checks, protected routes, invitation handling and RLS remain the source of authorization.
- No secrets or credentials were added.
- Administrator-managed portal identity values continue to take precedence over visual fallback values.

## 6. Verification results

| Check | Result | Notes |
|---|---|---|
| Source-level route and workflow inspection | Completed | Existing invitation and independent registration routes confirmed in source |
| Tenant shell test update | Added, not executed | Updated test asserts approved headline, compact Tenant variant, residential image fallback and descriptive copy |
| `npm ci --ignore-scripts --prefer-offline` | Blocked | Timed out after 300 seconds; project dependencies were not fully installed |
| TypeScript type-check | Not completed | Global `tsc` ran but could not resolve the project's missing `@types` packages because dependency installation was incomplete |
| Vitest | Not run | Vitest executable/package was unavailable in the incomplete dependency tree |
| ESLint | Not run | ESLint executable/package was unavailable in the incomplete dependency tree |
| Production build | Not run | Vite dependencies were unavailable in the incomplete dependency tree |
| Browser/responsive tests | Not run | Requires installed dependencies and browser runtime; no authenticated test credentials/backend access supplied |
| Live email/password, Google OAuth, password recovery, invitation and registration | Not run | No production or staging authentication session was available |

Environment note: runtime is Node `v22.16.0`. The lockfile contains packages whose declared engines require Node `^22.22.2` or newer (and some require `>=22.19.0`). Use the project's compatible Node version and rerun installation and all checks before release.

## 7. Remaining release checks

1. Install dependencies using Node `22.22.2` or newer, according to the strictest package engine in the lockfile.
2. Run `npm run typecheck`, `npm run lint`, the Tenant-specific tests, the full `npm test`, and `npm run build`.
3. Run Playwright/browser checks at 320, 360, 375, 390, 430, 768, 1024, 1280 and 1440px.
4. Verify email/password, Google OAuth, password recovery, verification resend, valid/invalid/expired invitation, independent registration and post-confirmation bootstrap against an authorized staging backend.
5. Regression-check Agency, Property Manager and Landlord login screens.
6. Confirm the administrator-configured Tenant logo/name/accent/tagline/background image overrides render correctly.

## 8. Deployment

No deployment was performed. Deploy only after the outstanding checks above pass in the intended staging/release environment. No production configuration or data was modified by this implementation.

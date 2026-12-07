# CALQULUS PMS — Platform Admin Login Implementation Handover

## Scope

Implemented the approved premium-purple Platform Admin login experience only. The Platform Admin dashboard and its components, navigation, routes, data workflows, and permissions were not redesigned or edited.

## Changes

- Replaced the legacy split login screen in `src/features/auth/pages/WebhostAuth.tsx` with a responsive estate-backed Platform Admin entry experience.
- Retained the existing `AuthContext` password sign-in service, `ensureSignedInRole(["webhost"])` authorization check, sanitized error handling, sign-out on wrong-role sessions, and `/webhost` success redirect.
- Retained the shared backend availability notice.
- Added a Platform Admin-specific password reset trigger using the existing Supabase reset flow. Recovery redirects to `/reset-password?portal=webhost`, and the existing reset page routes back to `/webhost/login`.
- Used the locally bundled office/property visual asset; no remote image dependency was introduced.
- Kept Platform Admin's existing premium-purple identity token (`#7043B8`).
- Kept the dedicated admin-domain route arrangement intact. No public portal-access card or public homepage link to Platform Admin was added.
- Added source-level regression assertions in `src/test/platformAdminLoginDesign.test.tsx`.

## Authentication controls intentionally not added

- Google sign-in was not displayed because the existing OAuth portal-intent contract supports manager, agency, and tenant only; it does not support `webhost`. Showing a Google button would imply an unverified Platform Admin OAuth workflow.
- A Remember Me checkbox was not added because the current Platform Admin login implementation has no dedicated remember-me behaviour. The existing Supabase session handling remains unchanged.

## Files changed

- `src/features/auth/pages/WebhostAuth.tsx`
- `src/features/auth/components/ForgotPasswordDialog.tsx`
- `src/test/platformAdminLoginDesign.test.tsx`
- `docs/platform-admin-login/PLATFORM_ADMIN_LOGIN_IMPLEMENTATION_HANDOVER_2026-12-06.md`

## Verification and limitations

- Source assertions and archive integrity are checked during packaging.
- Dependency installation was attempted with `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` but timed out. The partial `node_modules` directory was removed.
- Consequently Vitest, TypeScript, lint, production build, and browser/device tests were not run in this environment. The current runtime is Node `22.16.0`; the lockfile contains packages whose engine requirements are newer (including jsdom requiring Node `22.22.2` or later).
- No production authentication, database, dashboard, or deployment changes were made.

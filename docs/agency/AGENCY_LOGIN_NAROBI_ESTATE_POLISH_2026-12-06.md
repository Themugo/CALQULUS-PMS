# Agency login visual polish — 2026-12-06

## Scope

Updated the Agency sign-in presentation only. The public homepage, other portal identities, authentication providers, authorization, data, and application routes were not changed.

## Changes

- Added a locally bundled, optimized `narobi-estate-agency-hero.webp` estate image. The entrance sign reads **Narobi Estate**; it does not use the prior Ridgeview/Ridgeways name.
- Set the Agency portal's default background image to the Narobi Estate artwork. The existing Portal Identity Studio override remains supported because the runtime identity value still takes precedence over the default.
- Refined the Agency shell to a more compact, premium split-screen composition: tighter header and footer, more deliberate hero typography, sharper navy overlay, refined feature tiles, and a narrower white authentication surface.
- Preserved the Agency deep-navy identity and cyan accent.
- Preserved existing `AgencyAuth` behavior: email/password sign-in, Google sign-in, remember-me handling, unverified-email feedback, role-based redirect, and provisioning-only access messaging. Password recovery remains supplied by the existing shared `PortalLoginCard`.
- Updated the Agency shell test to assert the Narobi Estate default artwork.

## Files changed

- `src/assets/marketing/narobi-estate-agency-hero.webp` (new)
- `src/core/product/portalIdentity.ts`
- `src/features/auth/components/AgencyPortalChrome.tsx`
- `src/test/agencyAuthShell.test.tsx`

## Verification and limitations

- Source-level inspection confirms Agency login continues to use the existing auth page and shared login card; no auth handlers or route definitions were modified.
- The new hero is a local asset, not a remote dependency.
- Dependency installation was attempted with `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` but timed out after 120 seconds. The environment has Node `22.16.0`; the installed dependency metadata warns that `jsdom` requires Node `22.22.2` or newer and `undici` requires `22.19.0` or newer.
- Therefore Vitest, TypeScript, lint, production build, and browser-level responsive/auth journeys were not run. No production deployment or live sign-in was performed.

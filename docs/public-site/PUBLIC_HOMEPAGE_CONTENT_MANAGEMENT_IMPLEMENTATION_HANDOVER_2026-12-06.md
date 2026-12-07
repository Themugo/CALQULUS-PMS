# CALQULUS PMS — Public Homepage & Managed Portal Imagery Handover

**Date:** 6 December 2026  
**Baseline:** `CALQULUS-PMS-HOMEPAGE-FOLLOWUP-AUDIT-DESIGN-FIXES-20261206.zip`  
**Scope:** Existing Public Operations homepage, hero imagery, four public portal cards, and Platform Admin Public Site Studio.

## Source audit findings

- The public homepage already used a compact operations-first composition with a Kenyan estate hero, product preview mockup, four portal cards, core operations strip and trust strip.
- Platform Admin already had a Public Site Studio with a permission-gated `save_public_site_config` RPC and the `public-site-media` storage bucket.
- The Studio already exposed desktop/mobile hero image uploads and portal artwork uploads.
- The public homepage was not consuming those settings consistently: its hero background was hardcoded to the bundled Ridgeview image, while portal cards used fixed presentation images and fixed descriptions instead of the administrator's configured image and description.
- Portal destinations and visibility were editable in the Studio, allowing accidental loss of a portal card or a changed login destination.

## Implemented changes

### 1. Admin-managed hero image

- The homepage now reads the first enabled configured hero slide's desktop and mobile image.
- Desktop and mobile artwork are selected through a responsive `<picture>` element.
- The existing Ridgeview Estate, Nairobi image remains the default fallback and default presentation.
- The hero image alternative text is stored in the existing JSON public-site configuration and is editable in Public Site Studio.
- Broken configured hero imagery falls back to the bundled Ridgeview Estate image.
- The approved laptop and phone product presentation and homepage content hierarchy remain intact.

### 2. Admin-managed portal cards

- Public portal cards now use the saved portal image, description, title and alternative text.
- The existing four portal theme identities remain system-controlled:
  - Agency — deep navy.
  - Property Manager — garnet / maroon.
  - Landlord — premium blue.
  - Tenant — teal.
- Distinct Kenyan property image defaults are assigned to all four cards.
- If a configured portal image fails, its role-specific bundled image is used as fallback.
- The Studio exposes title, eyebrow/label, description, image, and image alternative text for each portal.

### 3. Preserve all four portal routes

- All four public portals are normalized as required entries even if a saved configuration omits one.
- The public cards remain enabled; the Studio no longer offers a control to hide a required portal.
- Portal destinations are canonicalized to the existing application routes: `/agency/login`, `/auth`, `/landlord/login`, and `/tenant/login`.
- The Studio displays each canonical destination as read-only information instead of allowing accidental route editing.
- Platform Admin remains absent from the public homepage. Its dedicated `/webhost/login` route is unchanged.

### 4. Content management security and persistence

- No new table or duplicate content source was introduced.
- The existing `platform_public_site_config` JSON record remains the persistence source.
- The existing `save_public_site_config` RPC requires an authenticated Platform Admin with `can_manage_platform_settings = true` and records `updated_by` / `updated_at`.
- Existing `public-site-media` storage policies permit public reads and restrict writes to authorized platform settings administrators.
- Image upload validation remains aligned with the configured bucket: JPEG, PNG, WebP and SVG, with an 8 MB limit.
- The existing publish action invalidates the public-site configuration query so the Studio reflects the published settings.

## Files changed

- `src/features/marketing/PublicLandingPage.tsx` — consume configured hero and portal assets/copy; add image fallbacks.
- `src/features/marketing/publicSiteConfig.ts` — add image alt-text fields, Kenyan defaults, and required canonical portal normalization.
- `src/features/webhost/pages/AdminPublicSiteStudio.tsx` — expose hero/portal alt text and make public portal visibility/routes system-controlled.
- `src/test/publicLanding.test.tsx` — cover managed hero/card imagery, descriptions and public route visibility.
- `src/test/publicSiteConfiguration.test.tsx` — cover four required portals, canonical routes, persisted image fields and Studio wiring.

## Database and deployment impact

- No database migration was added. The existing JSONB configuration accepts the added optional fields without a schema change.
- No production database, storage bucket, credentials, or deployment was modified.
- Existing public media storage and RPC authorization policies were inspected but not exercised against a live Supabase project in this environment.

## Verification status

| Check | Result |
|---|---|
| Source archive integrity before edits | PASS — `unzip -t` reported no corrupt members |
| Source inspection | PASS |
| Static workflow and route review | PASS |
| Targeted regression tests added | PASS — added, not executed |
| Dependency installation | BLOCKED — `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund` timed out twice |
| Runtime version | Node `v22.16.0`; dependency warnings specify `jsdom` requires `^22.22.2` and `undici` requires `>=22.19.0` |
| Vitest / TypeScript / ESLint / production build | NOT RUN — dependencies did not finish installing and local executables are unavailable |
| Authenticated browser tests | NOT RUN — no authenticated browser session or live backend credentials |
| Live CMS save/upload/publish | NOT RUN — no live Supabase verification |

## Remaining release checks

1. Use Node 22.22.2 or newer and run a clean `npm ci`.
2. Run `npx vitest run src/test/publicLanding.test.tsx src/test/publicSiteConfiguration.test.tsx`.
3. Run `npm run typecheck`, `npm run lint` and `npm run build`.
4. Sign in as a Platform Admin with `can_manage_platform_settings` and verify upload, preview, publish, refresh and public rendering.
5. Confirm an unauthorized role cannot upload or publish.
6. Browser-test 320, 360, 390, 430, tablet, 1366, 1440 and wide desktop widths.
7. Test all four portal sign-in destinations and confirm `/webhost/login` remains separate.

**Release status:** Source changes are implemented, but the project is not runtime-certified or production-deployed. Do not promote until the remaining checks pass.

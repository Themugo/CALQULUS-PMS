# CALQULUS PMS public homepage — follow-up audit and polish

Date: 2026-12-06
Scope: public homepage and public workspace access cards only.

## Source inspected

- `src/features/marketing/PublicLandingPage.tsx`
- `src/features/marketing/components/PublicShell.tsx`
- `src/features/marketing/components/PublicHeader.tsx`
- `src/features/marketing/components/MobileAppChrome.tsx`
- `src/features/marketing/publicConfig.ts`
- `src/features/marketing/propertyImages.ts`
- `src/shared/theme/tokens.ts`
- `src/test/publicLanding.test.tsx`
- `src/test/portalEntryVisualContract.test.ts`

## Findings and changes

1. **Portal identity mismatch on public cards.** The public homepage had hard-coded colours that contradicted the canonical portal identity tokens and the established portal palette. The cards now consume `CALQULUS_PORTAL_ACCENT`: Agency deep navy, Property Manager garnet, Landlord premium blue, and Tenant teal. Platform Admin remains absent from public portal access.
2. **Portal presentation polish.** The four portal cards now use a more restrained elevation, smaller hover movement, explicit keyboard focus treatment, reduced-motion-safe image movement, consistent image heights, and tighter content spacing.
3. **Role-specific property imagery.** Agency uses the Ridgeview Estate Nairobi hero; Property Manager uses the Nairobi apartment-block image; Landlord uses the Nairobi office/high-rise image; Tenant uses the residential apartment image. This keeps each portal visually distinct while remaining grounded in the locally bundled Kenyan property assets.
4. **Device preview finish.** The product preview's operations panel now has task labels and status chips rather than generic placeholder rows. The preview is labelled as a product interface, not live operational data.
5. **Regression coverage.** Added a homepage test asserting the four approved portal accents and confirming Platform Admin is not exposed as a public sign-in card.

## Existing architecture and workflows preserved

- Public header routes remain Overview, Workspaces, Plans, Support.
- Each public workspace card retains its existing configured `item.href` route.
- Sign-in and Request Access remain routed through the existing unified portal access paths.
- The public homepage does not expose Platform Admin.
- No vacant-property search or listing-discovery section was added.
- Pricing remains data-driven through the existing public tiers hook.
- No authentication, billing, tenancy, payment, database, RLS, or production configuration was changed.

## Verification status

- Source-level review completed.
- ZIP archive integrity checked after packaging.
- Dependency installation attempted with `npm ci --ignore-scripts --prefer-offline --no-audit --no-fund`, but timed out at 180 seconds.
- Environment Node version is v22.16.0; package dependencies report engine requirements including Node >=22.22.2 / >=22.19.0.
- Vitest, TypeScript, production build, and browser/device tests therefore remain **not run**. No runtime certification or production deployment is claimed.

## Follow-up before release

1. Install dependencies using Node 22.22.2 or newer.
2. Run `npm run typecheck`, `npx vitest run src/test/publicLanding.test.tsx src/test/portalEntryVisualContract.test.ts`, and `npm run build`.
3. Browser-check 320, 360, 390, 430, tablet, and desktop widths, including keyboard-only navigation, reduced motion, and the sticky header/mobile bottom bar interaction.
4. Verify all four portal routes in an authenticated staging environment. Do not treat the homepage card links alone as proof that sign-in or downstream workflows work.

# CALQULUS Public Site Configuration

The public marketing experience is now a persisted, platform-controlled presentation layer. It does not replace property, tenancy, billing, authentication, or portal data models.

## Admin control

WebHost administrators with `can_manage_platform_settings` can use **WebHost → Public Site** to publish:

- Hero copy, desktop/mobile artwork, overlay, sizing and slider timing.
- Property-category titles, descriptions, imagery, visibility and public destination.
- Manager, Landlord, Agency and Tenant portal presentation and imagery while retaining their real authentication destinations.
- Featured-property placeholders and promotional/ad cards.
- Homepage section visibility, order and approved density variants.

## Security model

The public site reads through `get_public_site_config()` and therefore exposes only the presentation JSON. The configuration table is not directly readable or writable by public clients. Writes go through `save_public_site_config(...)`, which checks the authenticated platform administrator's `can_manage_platform_settings` authority.

Public-site media lives in the `public-site-media` bucket. Anonymous reads are allowed because published homepage imagery is public; uploads and mutations require the same platform-settings authority.

## Design guardrails

The CMS is deliberately not an arbitrary page builder. Administrators control content and composition while the CALQULUS design system remains responsible for typography, accessibility, responsive behavior, navigation, status semantics and portal security.


## Public homepage composition update — 6 December 2026

The public `/` route now uses an operational access-desk composition rather than the legacy marketing-first hero/feature/testimonial funnel.

The live composition prioritises:
- Role-based workspace entry (Agency, Property Manager, Landlord, Tenant)
- Core property operations directory
- Public property category browsing
- Public property search
- Request-access and sign-in routes
- Privacy and access guidance

The existing public configuration contract remains in use for brand identity, portal destinations and descriptions, property categories, and public search configuration. Legacy hero slides, floating promotional cards, testimonials, trust logos, marketing overlays, and newsletter presentation are not rendered by the new homepage composition. Their stored configuration remains untouched for compatibility and potential future re-use.

Do not add live platform health, tenant totals, payment performance, or organization statistics to the public page unless a specifically approved public-safe data source and disclosure policy are implemented.

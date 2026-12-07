# CALQULUS PMS — Platform Command Centre implementation handover

Date: 2026-12-06

## Scope completed

This implementation polishes the existing WebHost/Platform Admin dashboard without replacing the established authentication, route tree, permission model, RLS policies, or data ownership boundaries.

### Dashboard presentation

- Reframed the dashboard heading as **Platform Command Centre** while retaining the existing `Master platform control room` route title and architecture.
- Added a responsive workspace shortcut strip that points to existing Organizations, Subscriptions, Operations, Security, and dashboard sections. It does not create shadow routes.
- Improved the executive layout with a paid-invoice trend chart and a role-record distribution panel.
- Applied the navy sidebar treatment to the command-centre dashboard and existing Admin surface while leaving the separate WebHost control-plane surface styling intact.
- Updated the header identity to distinguish Super Admin from delegated Platform Admin visually. This is presentation only; backend authorization remains authoritative.

### Data definitions and caveats

- **Organization accounts** is the count of `user_roles` rows with `manager` or `agency` roles. It is not a count from a canonical organizations table and can differ from unique organizations.
- **Users** is a sum of selected non-tenant role records (`manager`, `agency`, `webhost`, `landlord`, `submanager`). It is not a guaranteed unique `auth.users` count.
- **Properties** and **Units** are exact counts from their respective existing tables, subject to the active Supabase role/RLS context.
- **Paid invoice value this month** is the sum of `manager_invoices.amount` where `status = paid` and `paid_date` falls in the current month.
- **Pending + overdue invoice value** sums records with those statuses.
- **Managers with paid subscription invoices** counts distinct `manager_user_id` values among paid invoices where `invoice_type = subscription`. This is not authoritative active subscription lifecycle status.
- **Paid-to-billed ratio** is a lifetime paid invoice amount divided by total invoice amount from the queried `manager_invoices` set. It is not an accounting collection KPI unless the source table's full population and amount semantics are independently confirmed.
- The chart groups paid manager invoice values by `paid_date` over the most recent six calendar months. It is explicitly labelled as invoice value, not recognised revenue or a complete platform ledger.
- The account mix panel displays role records and explicitly warns that records may not equal unique authentication identities.
- The service health panel retains the existing probe implementation. Payments and notifications remain unavailable when not probed; deployments, servers, DNS and certificates remain explicitly uninstrumented.
- Alerts and activity remain sourced from `activity_logs` and continue through `withoutTenantEntities` filtering.

## Navigation, history, close and logout

- The shared `PortalDeskShell` already supplies React Router Back/Forward controls and browser-history integration. This implementation retains that component and does not introduce a second history stack.
- The shell already provides a mobile drawer with explicit close control, backdrop close and Escape dismissal.
- Sign-out remains connected to `AuthContext.signOut`; the shell exposes Sign out in both the header and sidebar.
- No application-level closable browser tabs existed in this portal; the dashboard does not use `window.close()` or invent a page-closing mechanism.
- The workspace strip uses existing route constants or in-page anchors. It does not fabricate route endpoints.

## Security and privacy

- No migrations, RLS policies, RPC permissions, roles, or production data were changed.
- Existing Super Admin/delegated-admin filtering in `WebhostLayout` and server-side authorization are preserved.
- The dashboard does not add direct tenant-table queries or expose tenant PII.
- Existing tenant-entity filtering for alerts and activity is retained.
- WebHost control-plane and Platform Admin surface identities remain separate in `webhostPaths.ts`; the visual treatment does not grant additional privileges.

## Deliberately not fabricated / outstanding

- No verified organization lifecycle status distribution was found in the inspected dashboard query contract; the dashboard therefore shows role-record mix instead of inventing Active/Trial/Suspended organization counts.
- No authoritative subscription lifecycle aggregation was added.
- No canonical platform revenue ledger or recognised-revenue calculation was inferred from manager invoices.
- No top-organizations-by-revenue ranking was added because the inspected invoice query does not provide a verified organization dimension and comparable attribution contract.
- No payment-provider, notification delivery, deployment, DNS, certificate, or hosting-server health was invented.
- No global entity search or notification centre was fabricated without a verified backend search/notification contract. Existing route navigation, audit, issues, security, and settings destinations remain available.

## Verification

- Source archive integrity was checked before extraction.
- Runtime dependency installation was attempted with `npm ci --ignore-scripts --prefer-offline`.
- Installation did not complete within either the 180-second or subsequent 300-second execution window.
- The environment reports Node `v22.16.0`; installed dependency metadata warns that `jsdom@30.0.1` requires Node `^22.22.2 || ^24.15.0 || >=26.0.0` and `undici@8.12.3` requires Node `>=22.19.0`.
- Consequently, TypeScript, Vitest, production build and authenticated browser certification have not been run and are not claimed as passing.
- No production database access, live Supabase query verification, deployment or external integration test was performed.

## Changed files

- `src/features/webhost/pages/AdminDashboard.tsx`
- `src/features/webhost/components/WebhostLayout.tsx`
- `docs/platform-admin/PLATFORM_COMMAND_CENTRE_IMPLEMENTATION_HANDOVER.md`

## Recommended next certification environment

Use Node `22.22.2` or a supported newer LTS matching the dependency engines, complete a clean install, run type-check/lint/unit tests/build, then perform authenticated Super Admin and delegated-admin browser journeys at 320, 360, 390, 430, 768, 1024, 1280 and 1440+ pixel widths. Confirm RLS and server-side permission boundaries in a controlled staging project before release.

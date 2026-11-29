# Manager dashboard information architecture

The five workspaces already exist as in-page tabs on `/` (Command center, Collections, Portfolio, Operations, Controls). The sidebar groups are separate and cover every route. This maps every manager route to one primary workspace and lists contextual entry points. No routes were added or duplicated.

| Route | Primary workspace | Contextual entry points |
|---|---|---|
| `/` | Command center | Today strip tiles, attention queue |
| `/billing` | Collections | Today strip (overdue), attention queue, quick action Record payment |
| `/payments` | Collections | Today strip (collected) |
| `/water-billing` | Collections | Property page, Water tab |
| `/statements` | Collections | Property page, Statement tab; owner statement pack on top |
| `/payouts` | Collections | Today strip (held for owners), Approvals |
| `/approvals` | Controls | Today strip (waiting), attention queue |
| `/properties`, `/properties/:id` | Portfolio | Dashboard properties panel |
| `/units` | Portfolio | Today strip (vacant) |
| `/landlords` (Owners) | Portfolio | Property page, Owner tab |
| `/management-control`, `/management-rules` | Portfolio | Settings |
| `/leases`, `/tenants`, `/invites`, `/vacation-notices`, `/tenant-screening` | Portfolio (occupancy) | Property page tabs; attention queue (expiring leases) |
| `/maintenance`, `/contracts` | Operations | Attention queue (urgent repairs) |
| `/reports` | Controls | Header View reports |
| `/dashboard/accountant`, `/leasing`, `/maintenance`, `/support` | Role homes for staff | Reached through `/` for matching sub-managers |
| `/platform-billing`, `/settings` | Account | Profile menu |
| `/onboarding`, `/onboarding/manager`, `/install` | Setup | Activation screen |

## Per workspace

| Workspace | Purpose | Main action queue | Permissions | Empty and error behaviour |
|---|---|---|---|---|
| Command center | What needs me today | Attention queue plus Today strip | Today strip needs portfolio money access | Panels sit in error boundaries; stats failure shows an error state with retry; Today strip hides itself if the server denies it |
| Collections | Cash, arrears, recovery | Ageing card, recovery automation | `view_invoices` for staff | Per-panel boundaries; collapsed groups mount only when opened |
| Portfolio | Properties, units, occupancy | Property list | `view_properties` and related | Properties list shows empty and error states |
| Operations | Maintenance and service | Work queue | `view_maintenance`, `view_contracts` | Panels in boundaries; deep panels collapsed |
| Controls | Approvals, close, governance | Approvals queue, owner payout settlement, financial close | Owner-only for decisions | Governance panels collapsed; decisions refused server-side for staff |

## Not implemented from the specification

- A property scope selector in the global header (see blockers in the implementation document).
- Splitting the five tabs into separate routes. Tabs remain in-page.

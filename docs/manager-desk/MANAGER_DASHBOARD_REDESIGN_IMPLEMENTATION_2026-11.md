# Manager dashboard: implementation status

## Built in this engagement (all before and during this specification)

- Manager Owner payouts page and Approvals page, reusing the agency components with manager-scoped server functions sharing one core.
- Today strip: collected today and month, overdue, held for owners with fee earned, waiting on you, vacant units.
- Arrears ageing card on the Collections tab; owner statement pack on Statements.
- Request-then-approve for waivers, discounts and write-offs (staff request, owner decides).
- Manager payment evidence: staff record outside-platform payments, owner accepts or rejects.
- Payout cap now net of fee and deductions, and refuses owner-collected properties.
- Role homes reachable for sub-managers by their permission profile; panel groups collapsed and lazy-mounted.
- Quick actions that act: Record payment, Send reminders (with confirm), Add tenant.
- Error and empty states on Statements, Contracts, Water Billing and the four role homes.

## Added in this pass

- Failed dashboard queries are errors, never zero.
- Pending approvals appear in the attention queue.
- Sidebar Reports matches its route guard.

## Not implemented, with reasons

| Item | Reason |
|---|---|
| Property scope selector in the header | It must filter every query hook without widening authorization. That touches all manager data hooks and needs a design decision on persistence and on how it interacts with assigned-property scope. |
| Five workspaces as separate routes | Tabs work today; separate routes would change URLs and tests. Needs your decision. |
| Failed payments, inspections and obligations in the attention queue | No verified single source in this pass; adding an unaudited count would break the "do not fabricate KPIs" rule. |
| Record-level alert destinations, due date, property, responsible party | Needs per-alert queries returning rows, not counts. |
| Collected rent including partial payments | Server RPC change, so a new migration, which needs approval. |
| Responsive checks at six widths, keyboard and accessibility pass | Not run. The app has not been run against real data and no browser pass was done. |
| Realtime subscription cleanup, duplicate query review | Not audited. |

## Restrictions respected

No deploy, commit or push. No remote database operation. No data fabricated. Existing migration SQL was not modified in this pass, but see finding 9 in the audit about migration 037 being edited earlier in this engagement.

# Phase 5 — Financial and Cross-Portal Acceptance

**Status: SOURCE CONTRACTS PASS; END-TO-END ACCEPTANCE NOT RUN**

## Source checks

Phase 4 source checks passed: 19/19 cross-portal contracts, property/tenancy 9/9, financial billing audit, due/payment routing audit, cross-role source audit and five-portal source check 12/12. The inspected source contains lifecycle migrations and tests for property/tenancy, leases, canonical financial billing, payment routing, water billing, maintenance, approvals, payouts and notifications.

## Acceptance matrix

| Scenario | Source-level evidence | Isolated live workflow |
|---|---|---|
| Property onboarding | Present; source checks pass | NOT RUN |
| Tenant onboarding | Present; source/test contracts inspected | NOT RUN |
| Rent billing and collection | Billing/payment controls present | NOT RUN |
| Water billing | Reading and billing migrations present | NOT RUN |
| Maintenance/work orders | Lifecycle and request controls present | NOT RUN |
| Financial statement/payout | Payout lifecycle and reconciliation sources present | NOT RUN |
| Platform administration | `/webhost` route protected in source | NOT RUN |

## Financial safety

No real payment was initiated and no provider callback was fabricated. No payment provider sandbox credentials were available. Therefore pending/confirmed/failed/reversed states, duplicate callback handling, partial/overpayments, credit/adjustment allocation, statements, expenses, management fees, landlord payouts and reconciliation were not tested against a controlled database/provider sandbox.

## Acceptance requirement

Execute each scenario with isolated test records and portal-specific test accounts. Verify authoritative database state, tenant balance and statements, payment idempotency, Agency/Manager/Landlord/Tenant view consistency, authorization denial for unrelated users, audit history and notification event status. Keep all financial execution inside an approved provider sandbox.

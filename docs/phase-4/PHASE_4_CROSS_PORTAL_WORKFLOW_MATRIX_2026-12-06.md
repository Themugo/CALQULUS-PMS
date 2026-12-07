# Phase 4 — Cross-Portal Workflow Matrix

**Evidence boundary:** This matrix records source-backed workflow presence and static contracts. A source reference is not proof of a live database transaction or authenticated browser journey.

| Workflow | Source-backed implementation inspected | Portals / visibility boundary | Phase 4 status |
|---|---|---|---|
| Property and tenancy lifecycle | `20260904000002_property_tenancy_operations_ecosystem.sql`; `MoveOutDialog.tsx`; `propertyTenancyOperationsIntegrity.test.ts` | Agency/Manager operational scope; landlord and tenant relationships remain permission-bound | Source contract PASS; live cross-portal test pending |
| Lease lifecycle | `20260903000017_lease_lifecycle_atomic.sql`; `20260903000024_contract_lease_lifecycle_atomic.sql`; `integration/lease-workflow.test.ts` | Authorized property/tenancy participants | Source present; browser/database validation pending |
| Tenant invitation/onboarding | `integration/tenant-invitation-workflow.test.ts`; tenant invitation API contract tests; tenant identity links | Agency/Manager invite; tenant account and tenancy identity | Source/test presence verified; authenticated end-to-end pending |
| Rent billing and financial position | `20260904000003_financial_billing_operations_ecosystem.sql`; tenant balance canonical RPC; financial billing integrity tests | Tenant, manager and landlord financial position RPCs | Source audit PASS; runtime reconciliation pending |
| Due dates and collection routing | `20260904000004_billing_due_payment_routing.sql`; billing routing components/tests | Tenant payment instructions and authorized operator configuration | Source audit PASS; provider sandbox verification pending |
| Payment confirmation/allocation | Payment lifecycle migrations; duplicate-prevention and confirmed-payment tests | Payment records remain subject to verified callback/authorized confirmation | Source protections present; live callback tests not run |
| Water readings and billing | `20260903000021_water_reading_lifecycle_atomic.sql`; `20260903000028_water_billing_lifecycle_atomic.sql`; shared `WaterBilling.tsx` | Authorized property/unit and billing participants | Source presence PASS; no real meter/DB validation |
| Maintenance/work orders | `20260903000022_maintenance_lifecycle_atomic.sql`; procurement/SLA migrations; tenant maintenance page | Tenant submits within tenant scope; operators manage authorized properties | Source presence PASS; authenticated journey pending |
| Vacation notices | `TenantVacationNotices.tsx`; atomic create/sign/attach RPC calls | Tenant ID scope and authorized management review | Source inspected; live authorization pending |
| Approvals | `AgencyApprovals.tsx`; atomic payment-evidence, invoice-adjustment and payout transition RPC calls | Authorized reviewer and workflow-specific permissions | Source presence PASS; policy/live transition tests pending |
| Statements and payouts | `AgencyPayouts.tsx`; `useLandlordPayouts.ts`; landlord statement page; payout lifecycle/reconciliation migrations | Landlord payout retrieval filters on `landlord_user_id`; Agency approval lifecycle | Source presence PASS; financial close reconciliation pending |
| Notifications | Notification retry and dedup migrations; maintenance notification invocation; retry tests | Recipient resolution and provider delivery need runtime validation | Source presence PASS; delivery not certified |
| Platform administration | `src/app/routes.ts` restricted `/webhost` routes | Platform Admin remains protected and outside public portal discovery | Static route check PASS; auth/browser test pending |

## Required end-to-end acceptance journey (not executed in this environment)

1. Create/assign a test property and unit under an isolated Agency/Manager account.
2. Invite a test tenant and associate the tenant to the intended lease/unit.
3. Activate the lease using the authoritative lifecycle path and verify occupancy/history.
4. Generate a test rent charge; inspect tenant, manager, agency and landlord views for consistent period/amount/balance.
5. Submit a sandbox payment and verify callback, idempotency, allocation and receipt without creating a real financial transfer.
6. Add controlled test water readings and verify consumption/tariff/charge calculations.
7. Submit and progress a maintenance request; verify status, assignment, evidence and cost authorization.
8. Request a landlord payout, exercise authorized approval and reconciliation, and verify landlord/agency statement consistency.
9. Attempt cross-organization, cross-property and cross-tenant resource access; confirm denial at API and database layers.
10. Repeat across the responsive viewport matrix and record browser evidence.

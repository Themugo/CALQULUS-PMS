# Phase 4 — Security and Data Integrity Audit

## Scope inspected

- Existing cross-role static audit: `scripts/cross-role-isolation-audit.mjs`.
- Property/tenancy lifecycle migration and audit script.
- Canonical financial billing migration and audit script.
- Billing due/payment routing migration and audit script.
- Tenant maintenance and vacation notice scoping.
- Landlord payout query scoping.
- Restricted `/webhost` route declarations.
- Payment duplicate-prevention and confirmed-payment regression test presence.
- Notification retry/deduplication migration and regression test presence.

## Findings

| Control | Source evidence | Static result | Runtime status |
|---|---|---|---|
| Atomic lease/tenancy lifecycle | `transition_lease_atomic`, tenancy history, occupancy refresh | PASS | DB concurrency/transaction test pending |
| Direct lease lifecycle write restriction | Migration revokes direct authenticated writes | PASS | Live grants/RLS not inspected |
| Canonical financial position | Tenant, manager and landlord position RPCs plus integrity audit RPC | PASS | Live ledger reconciliation pending |
| Billing due/payment routing | Due configuration, invoice due-date resolution and collection account controls | PASS | Provider sandbox test pending |
| Tenant maintenance scoping | Tenant identity required and tenant lookup scoped by `tenant_id` | PASS | API/storage object authorization pending |
| Tenant vacation notice scoping | Notice query scoped by tenant identity; atomic RPC mutations | PASS | Live object-level authorization pending |
| Landlord payout scoping | Payout retrieval filters on authenticated landlord user ID | PASS | Live RLS verification pending |
| Payment duplicate protection | Existing idempotency/duplicate-prevention and confirmed-payment tests | Presence PASS | Tests not executed |
| Notification retries/dedup | Retry/dedup migrations and test file | Presence PASS | Delivery/retry runtime not executed |
| Platform Admin route | `/webhost` route is protected | PASS | Authenticated role/permission test pending |
| Edge Function role/mutation boundary | Existing cross-role static scanner | PASS | Live JWT/API negative tests pending |

## Risks and unresolved verification

1. Static source checks cannot establish the effective grants and RLS policies in a deployed database. Execute the existing live RLS and isolation suites against a disposable controlled environment before release.
2. UI tenant scoping does not replace server-side object authorization. API, RPC, Storage and Edge Function access must be tested using real JWTs for multiple isolated organizations and tenants.
3. Financial calculations and migration definitions are present, but production ledger correctness, concurrent payment handling, reversals and reconciliation have not been exercised against a database in this run.
4. Notification event creation and retry controls exist; actual email/SMS/push provider configuration, delivery, retries and recipient privacy were not verified.
5. The install environment is below the locked jsdom/undici engine requirements and the clean install timed out. No runtime test claim is made.

## Safety decision

No production data was changed. No real payments were initiated. No secrets or environment credentials were added. No RLS/security policy was weakened. The static checks passed, but live security and data-integrity certification remains an explicit release gate.

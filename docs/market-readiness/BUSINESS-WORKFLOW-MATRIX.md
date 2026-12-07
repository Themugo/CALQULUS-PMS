# Business Workflow Matrix

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


Traceability verified today = source + automated test that actually ran. "Live" column is BLOCKED for every row (no live access, no deployed functions).

| Workflow | Route/UI | Server path | Automated evidence run today | Local | Live |
|---|---|---|---|---|---|
| Property → unit → tenant → lease golden path | Manager portal | RPCs | `golden_path_property_unit_tenant_lease.sql` 9/9 on fresh replay | PASS | BLOCKED |
| Atomic lease creation + overlap/cross-property blocks | Manager → Leases | `create_lease_atomic` | `golden_path_atomic_lease.sql` 3/3 (failed before fix F4) | PASS after fix | BLOCKED |
| Payment posting, idempotent replay, partial/over-payment | Callback → `process_payment_atomic` | SQL | `financial_integrity_payment_engine.sql` 8/8 | PASS | BLOCKED |
| Cross-manager isolation | — | RLS | `cross_manager_isolation.sql` (own rows only; forge refused) | PASS | BLOCKED |
| Tenant isolation / read matrix | Tenant portal | RLS | `tenant_isolation.sql`, `tenant_read_matrix.sql` | PASS | BLOCKED |
| Landlord invitation accept / reaccept / foreign token | Landlord onboarding | `accept_landlord_invitation` | `landlord_invitation_rpc.sql` | PASS | BLOCKED |
| Anonymous tenant writes refused | — | grants/RLS | `anon_tenant_write_lockdown.sql` 5/5 | PASS after fix F5 | BLOCKED |
| Public site, login shells, responsive | Public, 5 portals | — | Playwright (system Chrome) 60 pass / 17 fail / 24 skip | PARTIAL | BLOCKED |
| Registration, invitation e-mail, password reset | Auth | Edge Functions + GoTrue | Unit tests only | NOT TESTED end-to-end | BLOCKED |
| M-Pesa STK / Paystack / Stripe | Tenant pay | Edge Functions | Unit + contract tests (mocked) | NOT TESTED with provider | BLOCKED |
| Reports / exports | Manager | Edge `export-excel` etc. | Unit tests | NOT TESTED end-to-end | BLOCKED |

Twenty required browser journeys (prompt §11.3): journeys needing sign-in, payments or e-mail could not run (no backend/credentials). Public/login/responsive journeys ran (above).

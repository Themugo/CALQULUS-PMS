# Landlord desk audit (2026-11-30)

Method: scratch Postgres (all migrations + fixtures: 2 managers, 2 landlords, tenants/invoices/payments/documents for each), static review of landlord hooks/pages, and a read-only review of 8 edge functions. Live project NOT touched (still unreachable). Everything below is source-only until you apply it.

## Database
| Check | Result |
|---|---|
| Cross-landlord / cross-manager row sweep: for every RLS table with manager_id / landlord_user_id / property_id, landlord c1 reading manager f9 / landlord c2 data and vice versa | **No leaks.** 1 table errored (`tenant_claim_requests`, query error, not rows), 1 timed out (`commissions`, empty table) |
| 27 landlord SECURITY DEFINER RPCs | 24 scoped by `auth.uid()`; invitation-token lookup, `is_landlord_managed` (boolean only), `get_webhost_landlords` reviewed: no data beyond what they are meant to return |
| Always-true policies | none left (048 fixed `lease_renewal_cases`) |
| SECURITY DEFINER without pinned search_path | 14 fixed in migration 050 |

## Edge functions (fixed in source)
| # | Function | Severity | Finding | Fix |
|---|---|---|---|---|
| 1 | process-payment | High | Sub-manager without `can_record_payments` could record payments (RPC check bypassed under service role) | Permission checked in the function; also `manager_id` match |
| 2 | process-payment | Medium | Client-supplied `propertyId` and `recordedBy` persisted on the JWT path | Derived from the tenant / caller |
| 3 | generate-landlord-statement | Medium | A manager got income, deductions and tenant names for ALL of a shared landlord's properties, including other managers' | Manager callers limited to properties they manage |
| 4 | generate-landlord-statement | Low | Landlord callers received tenant name/unit | Tenant data stripped for landlords |
| 5 | send-bank-details-notification | Medium | Platform admin and sub-managers could email any manager's tenants a payment-redirection notice | Manager-only |
| 6 | create-payout / execute-payout | Medium | RPCs authorise via `auth.uid()` but were called with the service-role client, so they always failed with "Unauthenticated caller" (and any bypass would skip the checks). Neither is called by the frontend | RPCs called with the caller's JWT |
| 7 | process-payment | Low | Service-key compare was not timing-safe | `isServiceRoleRequest` |

## Still open (not fixed)
- initiate-shared-payment: PARTLY FIXED. A second prompt is now refused (409) while a pending/initiating transaction from the last 3 minutes exists for the same bills (source only, no schema change). Not race-free for truly simultaneous requests; that needs a unique index / reservation RPC (schema change, needs your approval). Overlap on non-primary invoices is also not caught.
- send-bank-details-notification: names in the email are client-supplied text (Low).
- initiate-shared-payment: payer-supplied phone can receive a prompt (Low, rate limited).
- create-agency-landlord-account: `pendingLandlordConsent` message but no consent email; account created with `email_confirm: true` (Low).
- Landlord screens not exercised in a browser with populated data (same backend limitation as the manager desk).
- Edge functions are not type-checked by tsc; run `deno check` locally before deploying.

## Round 2 additions (2026-11-30)
- `landlord_messages`: direct writes by `authenticated` are blocked by grants (SELECT only); sending/marking read goes through `send_landlord_message_atomic` / `mark_landlord_messages_read_atomic`, which validate property link and recipient. No finding. (I briefly suspected the FOR ALL policy was open; testing disproved it.)
- `landlord_bank_details`: landlord can change their own payout destination freely; managers can read it. Payout RPC snapshots the destination when marked paid. There is no change-notification or cooling-off step - consider one (product decision).
- Payout edge functions now take the caller-JWT client from `_shared/auth.ts` (`callerRpcClient`), keeping the "no direct createClient in high-risk functions" test intact.
- Observation: `authenticated` holds TRUNCATE/REFERENCES/TRIGGER table grants on scratch (Supabase defaults); not reachable through the REST API, but worth revoking in a future hardening migration.
- Full suite: 2088 passed, 1 failed (the createClient policy test, fixed above and re-run green).

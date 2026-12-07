# Edge Function Certification

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


## Inventory
99 directories; 98 deployable (`tests/` holds `integration.test.ts` only). **98/98 now declared** in `supabase/config.toml` with explicit `verify_jwt`. Live project: **0 deployed** (BLOCKED).

## verify_jwt=false (43) — alternative control present in source (enforced by test)
Classification by inspection: webhooks with provider signatures (Paystack HMAC-SHA512 on raw body + `timingSafeEqual`; Stripe `constructEventAsync`; bank webhook secret; SMS Twilio signature/shared secret), M-Pesa callback (per-transaction 32-byte callback secret, optional IP allow-list, `process_payment_atomic` advisory lock + allocation idempotency), cron/service (`rejectUnlessServiceOrCron`, constant-time), user flows via `withMiddleware`/`auth.getUser`, token flows (`activate-account`, `accept-admin-invitation`: fail-closed rate limit, hashed single-use token, expiry).

## Changes today
| Function(s) | Change |
|---|---|
| accept-admin-invitation | declared `verify_jwt=false` (invitee has no session) |
| send-admin-invitation, create-agency-landlord-account, retry-notification-failure | declared `verify_jwt=true` |
| `_shared/callbackIp.ts` (mpesa-callback, create-tenant-account) | IP from `cf-connecting-ip` / `x-real-ip` / **last** XFF hop |
| health-check | detail + metrics only for service/cron |
| auto-generate-invoices, generate-monthly-invoices, detect-fraud, export-excel, reconcile, seed-demo-data | constant-time service-role check |
| seed-demo-data | password from `DEMO_SEED_PASSWORD` secret |
| initiate-mpesa-stk-push, notify-manager-receipt-upload, send-bank-details-notification | lint fixes (dead assignment, const, control-char regex → `\p{Cc}`) |

**Operational note:** if `MPESA_CALLBACK_ALLOWED_IPS` is set in production, verify Safaricom callbacks still pass after deploy (the derived IP changed from first to last forwarded hop).

## Recommended (not implemented — needs sandbox)
M-Pesa: before allocation, independently confirm ResultCode 0 callbacks via STK Query (defence beyond the per-transaction secret).

## Not tested
Deno runtime execution (no Deno in workspace); observability coverage uplift (1/99 instrumented per prior audit — not changed today).

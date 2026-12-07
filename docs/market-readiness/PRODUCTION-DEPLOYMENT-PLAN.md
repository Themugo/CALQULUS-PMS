# Production Deployment Plan (not executed)

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


1. Rotate exposed credentials (B1). Confirm no unexpected sign-ins on those accounts.
2. Restore/wake the Supabase project; **identify whether it is production** (owner).
3. Create a Supabase **branch/staging project**; take a backup of production.
4. On staging: compare `schema_migrations` to the 326 local files; resolve renumbered versions (see DB certification); apply the 23 unapplied migrations; run `supabase/tests/rls/*.sql`.
5. Set Edge Function secrets (incl. `DEMO_SEED_PASSWORD` only on non-production, `CRON_SECRET`, provider keys); deploy all 98 functions with the declared `verify_jwt`.
6. Provider sandboxes: M-Pesa STK + callback, Paystack, Stripe; verify exactly-once posting.
7. Regenerate `src/integrations/supabase/types.ts` from staging; re-run typecheck/tests.
8. Merge `remediation/market-readiness-20261207` via PR; CI green.
9. Production: backup → migrations (approved) → functions → frontend (Vercel) → smoke (auth, isolation, read-only financial pages, health-check) → monitor.
Stop at any destructive or financially consequential step for explicit approval.

# Tenant portal audit (2026-12-01) - scratch DB + source only

Method: scratch Postgres with two managers, two landlords and two tenant users (one per manager); isolation sweeps across every RLS table; write-surface review; read-only review of all tenant-reachable edge functions. Live project NOT touched (unreachable). Nothing below is applied or deployed.

## Fixed (source / new migrations, unapplied live)
| # | Sev | Finding | Fix |
|---|---|---|---|
| 1 | **High** | Tenant could UPDATE their own `tenants` row directly: `manager_id`, `status`, `deposit_*`, `monthly_rent`, `credit_score`, `risk_*`, `portal_access_until`, unit/property links, management fields (reproduced on scratch) | Migration 053: trigger limits tenant self-edits to profile columns; managers, definer RPCs and service role unaffected |
| 2 | **High** | `check_rate_limit` is service-role only (migration 031) but callers passed anon/user clients and, in `activate-account`, an IP string for a uuid parameter. Sensitive paths fail closed, so tenant activation and Paystack payment were denied | `_shared/rateLimit.ts` always uses an internal service client and maps non-uuid keys to a stable uuid |
| 3 | **High** | `notify-manager-payment`: any tenant of a manager could send forged "payment received KES X" alerts (email/SMS/WhatsApp/push) and plant an `activity_logs` row as the manager | Service pipeline (or the manager themself) only; no frontend caller exists |
| 4 | Medium | `tenant_unit_links` / `tenant_guarantors` writable by tenants (inserted a link to another manager's unit, with that manager's id: reproduced) | Migration 054: generic policies SELECT-only; managers keep write via `manager_*` policies |
| 5 | Medium | `link_payer_to_unit_atomic`: any user could link their own payer party to any unit id and then read that unit's invoices via `get_my_payer_obligations` | Migration 051: manager / permitted sub-manager only |
| 6 | Medium | `notify-manager-receipt-upload`: free-text fields, no rate limit, SMS cost abuse | Fields sanitised/capped, amount validated, 10/hour per user |
| 7 | Medium | `create-dispute` called its RPC with the service client (always "Unauthenticated caller"); evidence URLs unvalidated | Caller-JWT client; evidence limited to 10 https links on the project storage host |
| 8 | Low | `verify-mpesa-stk-status`: null tenant_id matched null | Requires non-null match |
| 9 | **Perf** | RLS plan bloat: `count(*)` on `payment_transactions` took ~10.6 s, `invoices` ~3.5 s, `tenants` 11 ms->0.4 ms on tiny scratch data (1,589 / 800 plan nodes) | Migration 052: SECURITY DEFINER ownership helpers; now ~0.5 ms; semantics checked (A sees 4 invoices/3 payments, F9 and tenant see their own only) |

## Verified clean (scratch)
- Cross-manager and peer-tenant sweeps over all RLS tables with `manager_id` / `property_id` / `tenant_id`, incl. the 11 tables that previously timed out: **no rows leak**. `tenant_claim_requests` returns a query error for these probes (not rows).
- Tenants hold no direct write grants on `maintenance_requests`; creation goes through RPCs.
- Edge functions `initiate-mpesa-stk-push`, `mpesa-callback`, `get-payment-history`, `export-pdf`, `claim-tenant`, `sms-inbound-webhook`, `unsubscribe`, `retry-notification-failure`: no finding.

## Still open
- `initiate-paystack-payment`: no in-flight guard (double-charge on repeat clicks), weak phone normalisation (Low).
- `send-maintenance-notification`, `send-signature-notification`: tenant can replay/forge text to their own manager (Low).
- `create-invoice-checkout`: managers/webhost can create sessions for any manager's invoice; `Origin` header reflected into return URLs (Low).
- `create-tenant-account` invitee path has no per-IP limit; legacy raw tokens still match (Low).
- `verify-mpesa-payment`: small existence oracle on `bank_reference` (Low).
- Timing-unsafe service-key compares in `send-push-notification`, `apply-credit`, `seed-maintenance` (Low).
- `authenticated` also holds TRUNCATE/REFERENCES/TRIGGER table grants (not API-reachable).
- Other tenant-reachable tables with write grants were reviewed by policy text only; a full write-probe sweep per table is not done.
- Tenant screens were not exercised in a browser with populated data (no faithful backend in the sandbox).
- Edge function changes are not type-checked (`deno check` locally before deploying).

## Update 2026-12-02 — follow-up items

**Seven low-severity items:** fixed (see PHASE_2_OUTSTANDING_BLOCKERS.md, updates 2026-11-30/30b; static tests in `phase2Remaining.test.ts`). Still open by design: shared-payment race needs a unique index/reservation RPC (schema change, needs approval); initiate-shared-payment phone handling.

**deno check:** run locally with Deno 2.9.6 (esm.sh/deno.land unreachable here, so imports mapped to npm:). Errors left are pre-existing typing noise (`.catch` on PostgrestFilterBuilder, `_shared/auth.ts:124`, `seed-maintenance`), none from this work. Re-run `deno check` with your real import map before deploying.

**Write probes:** every authenticated-callable public function was called as a tenant with NULL args (`/tmp/fnprobe.sql`). Found and fixed in migrations: 056 (tenant agency payment policy used a non-existent column), 057 (11 functions could not find pgcrypto `digest()`), 058 (3 manager RPCs failed on every call: recovery communications, issued receipts, tenants-with-properties). Table privileges tightened in 055; tenant link tables SELECT-only in 054; profile self-update allow-list in 053. Tables with no rows in the scratch DB (86) were assessed by policy text plus grants, not by an INSERT test — marked BLOCKED for write evidence until run on a populated DB.
Unused and still broken (0 callers in src): `get_active_session_count`, `get_manager_recent_activity`, `get_properties_with_tenant_counts`. Left untouched; fix or drop in a later migration.
Remaining probe NOTICEs (NOT NULL violations from NULL args) are probe artifacts, not defects.

**Browser (tenant, scratch-DB-backed mock, not a real PostgREST):** 8 routes × desktop and mobile = 16 loads (/portal, payments, maintenance, contracts, documents, inbox, profile, vacation-notices): no crash, no access-denied, no horizontal overflow, no console errors, keyboard focus reachable. Filter/embed-heavy views still need a real PostgREST run.

**Staging note:** migrations 048–058 are scratch-applied only. 052 touches hot policies; stage before live.

## Update 2026-12-02 (b) — migration 059, payer/agency sweep
- Migration 059 repairs the three previously unused broken RPCs: `get_active_session_count` (auth.sessions.not_after), `get_manager_recent_activity` (entity_label), `get_properties_with_tenant_counts` (properties.occupied, integer casts). Scratch-tested; the scratch `auth.sessions` stub needed a `not_after` column to run it (real Supabase has it — verify live).
- Function probe re-run as manager, sub-manager F9, landlord, payer and agency: no schema-drift errors (remaining NOTICEs are NOT NULL from NULL args).
- Row-visibility sweep (every RLS table, payer and agency identities vs an unrelated manager): the payer sees only its own `payment_parties` row; agency identity with no links sees nothing extra. Not covered: agency identities WITH links, and payer calls with real arguments against another manager's data — still to do.
- Observation: creating a profile auto-grants the `manager` role in the scratch DB (signup trigger). If self-signup is meant to be manager-only, fine; if payer/agency accounts are created by other flows, confirm they remove that role.

## Update 2026-12-02 (c) — HIGH: unguarded SECURITY DEFINER functions (migrations 060, 061)
Method: every authenticated-callable function with ≤6 uuid/text/numeric/date args was called as a payer, an agency member and a tenant, passing another manager's tenant/property/invoice/agency/manager ids, inside a rolled-back subtransaction; any non-empty result was reviewed.
- **HIGH (fixed in 060):** `_approvals_core`, `_arrears_ageing_core`, `_client_money_core` took a manager id with no caller check and were executable by every authenticated user. Any logged-in account could read another manager's approvals queue, arrears ageing incl. top-debtor names/units, and client-money/landlord payout figures. Execute revoked from PUBLIC/anon/authenticated; the `get_manager_*`/`get_agency_*` wrappers (which check scope) still work (verified as manager A).
- **MEDIUM (fixed in 061):** `refresh_property_occupancy_atomic(property_id)` let any authenticated user lock, recompute and read the full `properties` row (payment_details, revenue) of any property. Now needs service role or `can_access_property`. Callers (`transition_lease_atomic`, `assign_tenant_unit_atomic`, `complete_unit_moveout`) are manager flows; re-test them live after applying.
- **LOW (fixed in 061):** `agency_id_for_user(uuid)` disclosed any user's agency id; now self/service role only (all in-repo callers pass self).
- Reviewed, acceptable: `get_tenant_manager_id`, `check_tier_allows_property`, `resolve_invoice_due_dates`, `calculate_*`, `hash_invite_token`, `is_system_landlord` (return non-sensitive or default values); `create_tenant_reference_request_atomic` takes only text args and derives the tenant from the caller.
- Privileged role functions (assign/remove manager role, provision/remove platform/webhost admin, transfer super admin, bootstrap, suspend/approve manager) all refuse tenant, payer, agency, sub-manager, landlord and plain-manager callers with an authorization error (probed). Agency member writes to agencies/members/defaults/catalog/policies/manager_profiles: all blocked.
- Not covered: functions with jsonb/array/other arg types or >6 args in this probe; webhost-as-caller positive paths; edge-function-side checks for these RPCs.
- **Deploy order:** 060/061 are urgent (information disclosure to any logged-in account) — apply with 052 staged first per the runbook; nothing here was applied live.

## Update 2026-12-05 — admin registration, roles and management (migrations 062–067)
Scope: signup trigger, user_roles protection, approval/suspension enforcement, sub-manager/landlord-team provisioning, platform-admin RPCs, admin-invitation / activation edge functions. All findings reproduced on the scratch DB; fixes are scratch-applied only.

| # | Sev | Finding | Fix |
|---|-----|---------|-----|
| 1 | CRITICAL | `remove_platform_admin_atomic`: guard `v_actor <> 'owner'` is NULL for a caller with no platform_admins row, so it never raised. Any authenticated user who knew a `platform_admins.id` could delete that admin and strip their webhost role (reproduced as a tenant). | 065 (`IS DISTINCT FROM`) |
| 2 | HIGH | Approval/suspension enforced only in the UI. A pending, rejected or suspended manager could still create properties, tenants, invoices, broadcasts and payment settings through the API (reproduced with `create_property_atomic`). | 062: statement-level write gate on 38 core tables via `actor_is_unapproved_operator()`; reads, onboarding and platform-billing tables untouched; sub-managers of an unapproved manager are blocked too |
| 3 | HIGH | `provision_submanager_atomic` accepted any user id: a manager could give the `submanager` role to a tenant (their resolved role changed) and overwrite another manager's sub-manager permissions (unique per user) and link them. | 063 |
| 4 | HIGH | `save_landlord_team_member_atomic` same flaw plus rewriting `manager_id` on another manager's sub-manager permission row (takeover). | 064 |
| 5 | MEDIUM | Sub-managers created through the form kept the signup trigger's pending `manager` role (resolved role = manager, listed in the webhost approval queue). | 063/064 delete the placeholder pending manager role/profile |
| 6 | MEDIUM | `transition_loan_application_atomic`: NULL property made the ownership guard NULL → any manager could transition it. | 066 |
| 7 | LOW | `accept_landlord_invitation` skipped the invited-email check when the JWT had no email claim. | 067 |

Reviewed, no change needed: `handle_new_auth_user` (client metadata cannot grant webhost/platform_admin/submanager/landlord; manager/agency start pending), `protect_user_roles_changes` and `protect_manager_profile_privileged_fields` triggers, direct writes to user_roles (privileges revoked in 055 — the `authenticated_inserts_own_role` and `webhost_manages_roles` policies are dead letters; drop them in a later cleanup), approve/suspend/transition manager RPCs, assign/remove manager role, provision/remove webhost, transfer super admin, `save_admin_permissions_atomic` (super admin only, single super admin enforced), sub-manager and team-member removal (ownership scoped), `send-admin-invitation` and `accept-admin-invitation` (webhost + permission check, hashed single-use 72h token, email-bound, role fixed to webhost), `activate-account` (consume-then-set, rate limited).

Open / not covered:
- Existing live accounts already in the broken state (sub-managers that also hold a pending `manager` role). Gate 062 treats a user linked to an approved manager as not blocked, but the stray role rows should be cleaned with a reviewed one-off query: pending `manager` rows whose user also has a `submanager` role and a `manager_submanagers` link.
- `supabase.auth.signUp` in `SubmanagerManagement.tsx` runs in the manager's browser; if email confirmation is off the session is replaced by the new user and the follow-up RPC runs as that user. Moving creation to an edge function (service role + the manager's token) is the safe design; not changed here.
- `landlord_invitations.token` is stored in plaintext (admin and tenant invitations are hashed). Hash it in a later migration.
- Platform-admin RPCs allow a second `owner` to be provisioned by an owner; the edge function comment says exactly one owner exists. Confirm intent.
- Gate 062 table list is explicit; new manager-writable tables need to be added to it. `payment_transactions` and `payment_allocations` are in it, so verify payment confirmation flows (service role) and tenant payments (non-manager callers) on a staging DB before live.
- Not run: browser evidence for admin screens; full vitest suite result is in the background log.

## Update 2026-12-05 (b) — browser check of webhost (admin) screens
Script: `docs/manager-desk/evidence/webhost-admin-check.cjs` (Playwright against the built app; backend calls answered from the scratch Postgres under RLS; equality filters applied, other filters ignored; count/head requests return no counts).
- Super-admin (owner) fixture: all 20 `/webhost/*` routes × desktop and mobile, fresh page load per route = 40 loads: no crash, no redirect, no horizontal page overflow, no console errors, keyboard focus reachable on all.
- Access gating (desktop and mobile): a limited admin (can_manage_managers only) reaches `/webhost` and `/webhost/organizations`, and is redirected to `/webhost` from `/webhost/users`, `/billing-rules`, `/settings` and `/audit`. A tenant opening `/webhost` or `/webhost/users` lands on `/portal`; a manager lands on `/`.
- Harness problems found and fixed while running (not app defects): the mock ignored filters (owner got the limited admin's permissions row) and returned a role row without `created_at` (made `/webhost/users` throw "Invalid time value"). A crash on one page also leaves the error screen up for later pushState navigation, so each route is now loaded fresh.
- Limits: the scratch data is thin, so many lists render empty (role counts on Users show 0 because the mock returns no counts). Mobile Users table is wider than the card and scrolls inside it (Level/actions clipped at 390px) — a usability note, not a failure. Forms and mutations (add webhost, approve manager, suspend) were not exercised in the browser; those paths were tested at the database level above.

## Update 2026-12-06 — NULL-guard hunt, payout authority (migrations 068–070)
Method: scanned every authenticated-callable function and every policy for guards of the form `IF x <> '…' AND …` / `NOT IN` where x can be NULL, then probed the hits and re-ran the cross-user function probe as a role-less account (sign-up with role metadata `none` creates an account with no role rows).
| # | Sev | Finding | Fix |
|---|-----|---------|-----|
| 1 | HIGH | `create_fraud_flag_atomic`, `transition_notification_failure_atomic`, `claim_notification_failure_retry_atomic`, `create_dispute_atomic`, `resolve_dispute_atomic` picked the caller's role with `SELECT role … LIMIT 1` (no ORDER BY). A role-less account got NULL, `v_role <> 'webhost' AND NOT EXISTS …` evaluated to NULL and did not raise: reproduced raising a fraud flag on any payment id. Multi-role accounts resolved to an arbitrary role. | 070: deterministic role order (unapproved managers ignored), missing role refused |
| 2 | MEDIUM | `create_payout_request_atomic` / `transition_payout_request_atomic`: same arbitrary role pick (a landlord who also held the placeholder pending manager role could be refused their own request; a pending/suspended manager counted as a manager). Any webhost role holder, including a limited admin, could create uncapped payout requests for any property and approve platform-routed payouts. | 068: landlord acting on own request resolves as landlord; staff need super_admin or can_manage_billing / can_manage_system_landlords and may only create payouts for platform-managed properties (cap checks stay for everyone else) |
| 3 | MEDIUM | Regression found in my own 062 gate: landlords/payers who signed up through the manager form carry a placeholder pending `manager` role and were blocked from their own gated writes (e.g. landlord payout requests). | 062 now exempts users holding an approved landlord/payer/tenant role |
| 4 | LOW | Landlord invitation acceptance left that placeholder manager role/profile in place (resolves the landlord as a pending manager, shows in the approval queue). | 069 removes it when pending and the user manages no property |
Role-less account probe against 5 victim ids per function: only benign results (zero balances, defaults, "invalid" token states, idempotent no-op delete).
Open: tenant/payer accounts created through the manager sign-up form may still hold the placeholder pending manager role (payer path not cleaned like landlord); `log_activity` / `log_security_event` also use the unordered role pick but only for logging; the live database may already contain stray pending manager rows (cleanup query to be reviewed, not run).

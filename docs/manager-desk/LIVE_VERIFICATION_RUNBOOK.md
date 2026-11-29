# Live verification runbook (for the owner to run; nothing here was run against the live project)

Why: every result in the Phase 2 documents comes from a scratch Postgres and a mocked browser. This runbook turns "works in my test setup" into evidence from your own project. Do it on a **branch or staging project first** if you can (Supabase branching or a second free project). The live project `hmgpltrjlsescfquqxeg` was unreachable from the sandbox on 2026-11-27 (connection timeout), so its state is UNKNOWN.

## 0. Before anything
1. `git status` and `git log -1` (record them). `git diff origin/main --stat -- supabase/migrations` should list only the new migrations 042 to 047 if you have not committed them yet.
2. Fix the CLI link: `supabase logout`, `supabase login`, `supabase link --project-ref hmgpltrjlsescfquqxeg`. If it still says "Resource has been removed", the project ref or token is wrong; do not continue.
3. `supabase migration list` (read-only). Note which migrations are already applied.

## 1. Apply (needs your explicit go-ahead, in order, together)
`supabase db push` applies pending migrations 037 to 047 in order. Do not apply 037 alone. Then deploy functions:
`supabase functions deploy set-tenant-sms-opt-out send-bulk-sms send-overdue-maintenance-notifications generate-landlord-statement`

## 2. Verify (read-only SQL, run in the SQL editor): `live_verification.sql`
Expect every line to say `PASS`. Send me the output and I will record it as live evidence.

## 3. Click-through as a real manager and a real sub-manager
Use `docs/engineering/MANAGER_CLICK_THROUGH_CHECKLIST.md`. Add: pick a property in the header selector and confirm the dashboard KPI row narrows; open a cold deep link such as `/properties` after login and confirm you stay on it (earlier unexplained bounce to `/`); sign in as a sub-manager with no invoice permission and confirm `/payouts` and `/approvals` send you home.

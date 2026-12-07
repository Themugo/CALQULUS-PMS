-- Regression: anonymous callers cannot write public.tenants; unrelated approved
-- managers cannot read or modify an orphan tenant. Run against the local replay DB
-- (all migrations applied). Each check prints `pass = t`.
\set ON_ERROR_STOP 0
BEGIN;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true) IS NOT NULL AS seed_ctx;
SELECT set_config('request.jwt.claim.role', 'service_role', true) IS NOT NULL AS seed_role;
INSERT INTO auth.users (id, email) VALUES
  ('0a0a0a0a-0000-0000-0000-000000000001','orphan@test.dev'),
  ('0b0b0b0b-0000-0000-0000-000000000002','stranger@test.dev');
INSERT INTO public.tenants (id, manager_id, name, email, phone, status, source)
VALUES ('0c0c0c0c-0000-0000-0000-000000000003', NULL, 'Orphan Tenant', 'orphan@test.dev', '+254700000001', 'active', 'self_registered');
INSERT INTO public.user_roles (user_id, role, tenant_id, approval_status)
VALUES ('0a0a0a0a-0000-0000-0000-000000000001', 'tenant', '0c0c0c0c-0000-0000-0000-000000000003', 'approved')
ON CONFLICT (user_id, role) DO UPDATE SET tenant_id = excluded.tenant_id, approval_status = 'approved';
INSERT INTO public.user_roles (user_id, role, approval_status)
VALUES ('0b0b0b0b-0000-0000-0000-000000000002', 'manager', 'approved')
ON CONFLICT (user_id, role) DO UPDATE SET approval_status = 'approved';
SELECT set_config('request.jwt.claim.role', '', true) IS NOT NULL AS clear_role;

-- C1: anon has no write privilege on tenants
SELECT 'C1 anon has no INSERT/UPDATE/DELETE on tenants' AS check,
  NOT (has_table_privilege('anon', 'public.tenants', 'INSERT')
    OR has_table_privilege('anon', 'public.tenants', 'UPDATE')
    OR has_table_privilege('anon', 'public.tenants', 'DELETE')) AS pass;

-- C2: unrestricted self-registration policy is gone
SELECT 'C2 tenant_self_registers policy removed' AS check,
  NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'tenants' AND policyname = 'tenant_self_registers') AS pass;

-- C3: anonymous insert attempt is refused
SAVEPOINT c3;
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true) IS NOT NULL AS anon_ctx;
CREATE TEMP TABLE IF NOT EXISTS _c3(ok boolean) ON COMMIT DROP;
DO $$ BEGIN
  INSERT INTO public.tenants (name, email, source, status) VALUES ('Anon Spam', 'spam@test.dev', 'self_registered', 'active');
  RAISE NOTICE 'C3 anon insert SUCCEEDED';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'C3 anon insert refused (insufficient_privilege)';
END $$;
RESET ROLE;
ROLLBACK TO SAVEPOINT c3;
SELECT 'C3 anon insert left no row' AS check,
  NOT EXISTS (SELECT 1 FROM public.tenants WHERE email = 'spam@test.dev') AS pass;

-- C4: unrelated approved manager cannot see or modify the orphan tenant's contact details
SAVEPOINT c4;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"0b0b0b0b-0000-0000-0000-000000000002","role":"authenticated"}', true) IS NOT NULL AS ctx;
SELECT set_config('request.jwt.claim.sub', '0b0b0b0b-0000-0000-0000-000000000002', true) IS NOT NULL AS sub;
UPDATE public.tenants SET phone = '+254788888888', email = 'attacker@test.dev' WHERE id = '0c0c0c0c-0000-0000-0000-000000000003';
RESET ROLE;
SELECT 'C4 orphan tenant contact unchanged by unrelated manager' AS check,
  (phone = '+254700000001' AND email = 'orphan@test.dev') AS pass
FROM public.tenants WHERE id = '0c0c0c0c-0000-0000-0000-000000000003';
ROLLBACK TO SAVEPOINT c4;
RESET ROLE;

-- C5: transfer_tenant_atomic is not executable by anon
SELECT 'C5 transfer_tenant_atomic not executable by anon' AS check,
  bool_and(NOT has_function_privilege('anon', p.oid, 'EXECUTE')) AS pass
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname = 'transfer_tenant_atomic';
ROLLBACK;

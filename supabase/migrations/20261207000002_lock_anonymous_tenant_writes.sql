-- 20261207000002: close anonymous writes to public.tenants.
--
-- DEFECT (verified on a fresh replay of all migrations, see
-- supabase/tests/rls/anon_tenant_write_lockdown.sql):
--   Policy "tenant_self_registers" (20260506000030) is FOR INSERT with no role
--   restriction and WITH CHECK (manager_id IS NULL AND source = 'self_registered').
--   Combined with the platform-default INSERT grant to `anon`, any holder of the
--   public anon key could insert tenant rows without signing in (record spam /
--   pollution of the orphan-tenant pool that managers can claim).
--   No client or Edge Function inserts tenants with source = 'self_registered'
--   through PostgREST; tenant creation runs in Edge Functions with the service
--   role (RLS bypassed), so the policy is unused.
--
-- FIX (additive, reversible, no data modified):
--   * drop the unused, unrestricted policy;
--   * revoke INSERT/UPDATE/DELETE on public.tenants from anon (authenticated keeps
--     its grants; RLS policies continue to govern authenticated writes);
--   * revoke EXECUTE on the transfer_tenant_atomic wrapper from anon/PUBLIC (the
--     delegated transfer_tenant_management_atomic already rejects non-authenticated
--     callers; this removes the needless anonymous entry point).
--
-- Rollback: GRANT INSERT, UPDATE, DELETE ON public.tenants TO anon; recreate the
-- policy from 20260506000030 — not recommended.

DROP POLICY IF EXISTS "tenant_self_registers" ON public.tenants;

REVOKE INSERT, UPDATE, DELETE ON public.tenants FROM anon;

DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'transfer_tenant_atomic'
  LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', r.sig);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
  END LOOP;
END $$;

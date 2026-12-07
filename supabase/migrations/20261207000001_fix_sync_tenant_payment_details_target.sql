-- 20261207000001: restore sync_tenant_payment_details to write payment terms to the
-- table that actually holds them.
--
-- DEFECT (found by replaying every migration onto an empty database and running
-- supabase/tests/rls/golden_path_atomic_lease.sql):
--   20260811000001_security_definer_rpc_hardening rewrote this function to
--   UPDATE public.tenants SET house_deposit, water_deposit, other_charges_desc,
--   payment_day, paybill, account_ref, tenancy_type ... — none of those columns
--   exist on public.tenants (they live on public.tenant_payment_details, created
--   in 20260506000016). 20260909000048 carried the same body forward.
--   PL/pgSQL resolves columns at call time, so every migration applies cleanly but
--   every call fails with: column "house_deposit" does not exist. Consequences on a
--   schema built from these migrations:
--     * create_lease_atomic (PERFORMs this function) aborts -> lease creation fails;
--     * create-tenant-account's call fails -> tenant payment details never populated.
--
-- FIX: keep the 048 authorization block unchanged; restore the original upsert into
-- tenant_payment_details (20260506000016 semantics); sync only columns that exist on
-- tenants. The 0811/048 version's implicit ownership rule is kept: when the tenant
-- does not belong to p_manager_id nothing is written (same silent no-op as its
-- `WHERE id = p_tenant_id AND manager_id = p_manager_id`).
--
-- Additive and idempotent: CREATE OR REPLACE with the identical signature; grants
-- re-asserted exactly as left by 20260903000032 (service_role only). No data is
-- modified by this migration. Rollback: re-apply the 20260909000048 definition
-- (not recommended — it is the broken body).

CREATE OR REPLACE FUNCTION public.sync_tenant_payment_details(
  p_tenant_id uuid,
  p_manager_id uuid,
  p_property_id uuid DEFAULT NULL::uuid,
  p_unit_id uuid DEFAULT NULL::uuid,
  p_monthly_rent numeric DEFAULT NULL::numeric,
  p_house_deposit numeric DEFAULT NULL::numeric,
  p_water_deposit numeric DEFAULT NULL::numeric,
  p_other_charges numeric DEFAULT NULL::numeric,
  p_other_charges_desc text DEFAULT NULL::text,
  p_payment_day integer DEFAULT 1,
  p_paybill text DEFAULT NULL::text,
  p_account_ref text DEFAULT NULL::text,
  p_tenancy_type text DEFAULT 'standard'::text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id IS DISTINCT FROM auth.uid()
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_record_payments') THEN
      RAISE EXCEPTION 'Unauthorized: Manager mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Ownership: only the tenant's own manager's terms may be written.
  IF p_tenant_id IS NULL OR p_manager_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.tenants t WHERE t.id = p_tenant_id AND t.manager_id = p_manager_id
  ) THEN
    RETURN;
  END IF;

  INSERT INTO public.tenant_payment_details (
    tenant_id, manager_id, property_id, unit_id,
    monthly_rent, house_deposit, water_deposit,
    other_charges, other_charges_desc,
    deposit_balance,
    payment_day, paybill_number, account_reference, tenancy_type
  ) VALUES (
    p_tenant_id, p_manager_id, p_property_id, p_unit_id,
    p_monthly_rent, p_house_deposit, p_water_deposit,
    p_other_charges, p_other_charges_desc,
    COALESCE(p_house_deposit, 0) + COALESCE(p_water_deposit, 0),
    COALESCE(p_payment_day, 1), p_paybill, p_account_ref, COALESCE(p_tenancy_type, 'standard')
  )
  ON CONFLICT (tenant_id) DO UPDATE SET
    manager_id         = EXCLUDED.manager_id,
    property_id        = COALESCE(EXCLUDED.property_id, tenant_payment_details.property_id),
    unit_id            = COALESCE(EXCLUDED.unit_id, tenant_payment_details.unit_id),
    monthly_rent       = COALESCE(EXCLUDED.monthly_rent, tenant_payment_details.monthly_rent),
    house_deposit      = COALESCE(EXCLUDED.house_deposit, tenant_payment_details.house_deposit),
    water_deposit      = COALESCE(EXCLUDED.water_deposit, tenant_payment_details.water_deposit),
    other_charges      = COALESCE(EXCLUDED.other_charges, tenant_payment_details.other_charges),
    other_charges_desc = COALESCE(EXCLUDED.other_charges_desc, tenant_payment_details.other_charges_desc),
    payment_day        = COALESCE(EXCLUDED.payment_day, tenant_payment_details.payment_day),
    paybill_number     = COALESCE(EXCLUDED.paybill_number, tenant_payment_details.paybill_number),
    account_reference  = COALESCE(EXCLUDED.account_reference, tenant_payment_details.account_reference),
    tenancy_type       = COALESCE(EXCLUDED.tenancy_type, tenant_payment_details.tenancy_type),
    updated_at         = now();

  -- Keep the denormalised tenant fields that genuinely exist on public.tenants in step.
  UPDATE public.tenants
  SET
    property_id               = COALESCE(p_property_id, property_id),
    unit_id                   = COALESCE(p_unit_id, unit_id),
    monthly_rent              = COALESCE(p_monthly_rent, monthly_rent),
    other_charges             = COALESCE(p_other_charges, other_charges),
    other_charges_description = COALESCE(p_other_charges_desc, other_charges_description),
    updated_at                = now()
  WHERE id = p_tenant_id AND manager_id = p_manager_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_tenant_payment_details(uuid, uuid, uuid, uuid, numeric, numeric, numeric, numeric, text, integer, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_tenant_payment_details(uuid, uuid, uuid, uuid, numeric, numeric, numeric, numeric, text, integer, text, text, text) TO service_role;

COMMENT ON FUNCTION public.sync_tenant_payment_details(uuid, uuid, uuid, uuid, numeric, numeric, numeric, numeric, text, integer, text, text, text) IS
  'Upserts tenant payment terms into tenant_payment_details (and syncs existing tenants columns). Fixed 2026-12-07: 0811/048 bodies targeted non-existent tenants columns.';

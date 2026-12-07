-- 062: SECURITY: manager approval/suspension was enforced only in the UI. Every manager RPC and policy tests only
-- "has role manager", so a self-signed-up manager still PENDING approval, a REJECTED manager and a SUSPENDED manager
-- could keep creating properties/tenants/invoices, sending broadcasts and changing payment settings through the API.
-- This adds a statement-level write gate on the core operational tables. It fires inside SECURITY DEFINER RPCs too
-- (auth.uid() is the caller). It does NOT touch reads, onboarding/billing-recovery tables, the service role, or
-- callers who are not managers/agencies/sub-managers (tenants, landlords, payers, webhost/platform admins), including
-- landlords/payers/tenants that also carry the placeholder pending manager role.
-- Roles with approval_status NULL are treated as approved (same as provision_submanager_atomic).

CREATE OR REPLACE FUNCTION public.actor_is_unapproved_operator()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL OR auth.role() IS DISTINCT FROM 'authenticated' THEN false
    -- platform staff and fully approved operators are never blocked
    WHEN EXISTS (SELECT 1 FROM public.user_roles ur
                 WHERE ur.user_id = auth.uid()
                   AND (ur.role IN ('webhost','platform_admin')
                        OR (ur.role IN ('manager','agency') AND COALESCE(ur.approval_status,'approved') = 'approved'))) THEN false
    -- landlords, payers and tenants who registered through the manager sign-up form still carry the placeholder pending
    -- 'manager' role; they act in their own portal and must not be blocked there
    WHEN EXISTS (SELECT 1 FROM public.user_roles ur
                 WHERE ur.user_id = auth.uid() AND ur.role::text IN ('landlord','payer','tenant')
                   AND COALESCE(ur.approval_status,'approved') = 'approved') THEN false
    -- a sub-manager linked to an approved manager (accounts created through the sub-manager form also carry a
    -- stray pending 'manager' role from the signup trigger; they act under their manager, not as a manager)
    WHEN EXISTS (SELECT 1 FROM public.manager_submanagers ms
                 JOIN public.user_roles mr ON mr.user_id = ms.manager_id AND mr.role IN ('manager','agency')
                 WHERE ms.submanager_user_id = auth.uid()
                   AND COALESCE(mr.approval_status,'approved') = 'approved') THEN false
    -- a manager/agency whose own approval is not 'approved'
    WHEN EXISTS (SELECT 1 FROM public.user_roles ur
                 WHERE ur.user_id = auth.uid() AND ur.role IN ('manager','agency')
                   AND COALESCE(ur.approval_status,'approved') <> 'approved') THEN true
    -- a sub-manager working for a manager who is not approved
    WHEN EXISTS (SELECT 1 FROM public.manager_submanagers ms
                 JOIN public.user_roles mr ON mr.user_id = ms.manager_id AND mr.role IN ('manager','agency')
                 WHERE ms.submanager_user_id = auth.uid()
                   AND COALESCE(mr.approval_status,'approved') <> 'approved'
                   AND NOT EXISTS (SELECT 1 FROM public.user_roles ok
                                   WHERE ok.user_id = ms.manager_id AND ok.role IN ('manager','agency')
                                     AND COALESCE(ok.approval_status,'approved') = 'approved')) THEN true
    ELSE false
  END
$$;

CREATE OR REPLACE FUNCTION public.block_unapproved_operator_writes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF public.actor_is_unapproved_operator() THEN
    RAISE EXCEPTION 'Your account is not approved for this action' USING ERRCODE = '42501';
  END IF;
  RETURN NULL;
END $$;

REVOKE EXECUTE ON FUNCTION public.actor_is_unapproved_operator() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.block_unapproved_operator_writes() FROM PUBLIC, anon, authenticated;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'properties','units','tenants','leases','invoices','physical_invoices','physical_receipts','other_charges',
    'invoice_adjustments','invoice_adjustment_requests','payment_collection_accounts','payout_requests','owner_payout_batches',
    'property_landlords','landlord_invitations','broadcast_campaigns','messages','tenant_notices','bank_integration_settings',
    'mpesa_settings','maintenance_requests','expenditures','unit_deposit_ledger','tenant_credit_ledger','manager_submanagers',
    'submanager_permissions','submanager_property_assignments','management_vendors','tenant_blacklist','payment_share_links',
    'controlled_statement_releases','webhook_secrets','property_deductions','property_billing_config','unit_charge_configs',
    'tenant_unit_links','payment_allocations','payment_transactions'
  ] LOOP
    IF to_regclass('public.'||t) IS NOT NULL THEN
      EXECUTE format('DROP TRIGGER IF EXISTS trg_block_unapproved_operator_writes ON public.%I', t);
      EXECUTE format('CREATE TRIGGER trg_block_unapproved_operator_writes BEFORE INSERT OR UPDATE OR DELETE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION public.block_unapproved_operator_writes()', t);
    END IF;
  END LOOP;
END $$;

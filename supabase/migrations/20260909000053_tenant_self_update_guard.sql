-- 053: a tenant could UPDATE their own tenants row through the API (policy tenant_updates_own_profile
-- has no column limit) and rewrite manager_id, monthly_rent, deposit_balance, status, credit_score,
-- risk flags, portal_access_until, unit/property links... Only profile columns may change when
-- the caller is the tenant themselves and writes directly through the API role. SECURITY DEFINER
-- RPCs (run as the function owner) and manager/agency/webhost/service callers are unaffected.
CREATE OR REPLACE FUNCTION public.guard_tenant_self_update()
RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $f$
DECLARE
  v_allowed text[] := ARRAY['name','phone','whatsapp','photo_url','national_id','id_type','date_of_birth','gender',
    'nationality','employment_status','employer_name','employer_phone','employer_address','occupation','monthly_income',
    'emergency_contact_name','emergency_contact_phone','emergency_contact_relationship','previous_landlord_name',
    'previous_landlord_phone','previous_address','adults_count','children_count','id_document_url','proof_of_income_url',
    'sms_opt_out','sms_opt_out_at','updated_at'];
  v_uid uuid := auth.uid();
BEGIN
  IF current_user <> 'authenticated' OR v_uid IS NULL THEN
    RETURN NEW;  -- definer RPCs, service role, migrations
  END IF;
  IF OLD.manager_id IS NOT DISTINCT FROM v_uid THEN
    RETURN NEW;  -- the manager of this tenant
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = v_uid AND ur.role = 'tenant' AND ur.tenant_id = OLD.id) THEN
    RETURN NEW;  -- not the tenant themselves: other policies decide
  END IF;
  IF (to_jsonb(NEW) - v_allowed) IS DISTINCT FROM (to_jsonb(OLD) - v_allowed) THEN
    RAISE EXCEPTION 'Tenants may only update their own profile details' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$f$;
DROP TRIGGER IF EXISTS trg_guard_tenant_self_update ON public.tenants;
CREATE TRIGGER trg_guard_tenant_self_update BEFORE UPDATE ON public.tenants
  FOR EACH ROW EXECUTE FUNCTION public.guard_tenant_self_update();

-- Migration 047 (found in Phase 2 sweep 2026-11-28). Not yet applied to any live database.
-- DEFECT: can_manage_payment_scope treated ANY sub-manager membership row as a full manager for payment collection
-- accounts (owner payout destinations) via save_payment_collection_account_atomic, ignoring permissions and property
-- assignments. FIX: sub-managers qualify only through finance_scope_manager_id() (migration 040).
-- NOTE: roughly 90 other SECURITY DEFINER functions and 13 policies check sub-manager membership the same way; they are
-- listed in docs/manager-desk/PHASE_2_OUTSTANDING_BLOCKERS.md and need an owner decision on a single permission helper.
CREATE OR REPLACE FUNCTION public.can_manage_payment_scope(p_property_id uuid, p_unit_id uuid, p_agency_id uuid, p_landlord_user_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_property public.properties%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RETURN false; END IF;
  IF p_unit_id IS NOT NULL THEN
    SELECT p.* INTO v_property FROM public.units u JOIN public.properties p ON p.id=u.property_id WHERE u.id=p_unit_id;
  ELSIF p_property_id IS NOT NULL THEN
    SELECT * INTO v_property FROM public.properties WHERE id=p_property_id;
  END IF;
  IF p_agency_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.agencies a WHERE a.id=p_agency_id AND (a.manager_id=v_uid OR EXISTS (SELECT 1 FROM public.agency_members am WHERE am.agency_id=a.id AND am.member_user_id=v_uid AND am.is_active AND lower(am.role_in_agency) IN ('owner','admin','manager')))) THEN RETURN false; END IF;
    IF v_property.id IS NOT NULL AND v_property.agency_id IS DISTINCT FROM p_agency_id THEN RETURN false; END IF;
  END IF;
  IF p_landlord_user_id IS NOT NULL THEN
    IF v_property.id IS NULL OR NOT EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=v_property.id AND pl.landlord_user_id=p_landlord_user_id) THEN RETURN false; END IF;
    IF p_landlord_user_id<>v_uid AND NOT (v_property.manager_id=v_uid OR public.finance_scope_manager_id() IS NOT DISTINCT FROM v_property.manager_id) THEN RETURN false; END IF;
  END IF;
  IF v_property.id IS NOT NULL AND (v_property.manager_id=v_uid OR public.finance_scope_manager_id() IS NOT DISTINCT FROM v_property.manager_id) THEN RETURN true; END IF;
  IF p_landlord_user_id=v_uid THEN RETURN true; END IF;
  IF p_agency_id IS NOT NULL THEN RETURN true; END IF;
  RETURN false;
END $function$;

-- 051: a payer can no longer link THEIR OWN party to ANY unit by id (it exposed that unit's
-- invoices/balances via get_my_payer_obligations). Linking is manager / permitted sub-manager only.
CREATE OR REPLACE FUNCTION public.link_payer_to_unit_atomic(p_payer_party_id uuid, p_unit_id uuid, p_relationship text DEFAULT NULL::text)
 RETURNS payer_unit_links
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.payer_unit_links%ROWTYPE; v_property uuid; v_manager uuid;
BEGIN
  SELECT property_id INTO v_property FROM public.units WHERE id=p_unit_id;
  SELECT manager_id INTO v_manager FROM public.properties WHERE id=v_property;
  IF v_property IS NULL OR v_manager IS NULL THEN RAISE EXCEPTION 'Unit not found' USING ERRCODE='P0002'; END IF;
  IF auth.uid()<>v_manager AND NOT public.submanager_allows(v_manager, auth.uid(), 'can_record_payments') THEN
    RAISE EXCEPTION 'Unit payer link unauthorized' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.payer_unit_links(payer_party_id,unit_id,property_id,tenant_id,relationship)
  VALUES(p_payer_party_id,p_unit_id,v_property,(SELECT tenant_id FROM public.leases WHERE unit_id=p_unit_id AND status IN ('active','Active') ORDER BY start_date DESC LIMIT 1),p_relationship)
  ON CONFLICT(payer_party_id,unit_id) DO UPDATE SET is_active=true,relationship=EXCLUDED.relationship,tenant_id=EXCLUDED.tenant_id,property_id=EXCLUDED.property_id
  RETURNING * INTO v;
  RETURN v;
END $function$;

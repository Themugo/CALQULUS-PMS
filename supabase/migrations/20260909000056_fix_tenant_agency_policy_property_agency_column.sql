-- 056: get_tenant_effective_agency_payment_policy selected properties.agency_id, a column dropped by
-- 20260603000000_remove_agency_id_from_properties.sql, so every call failed with "column p.agency_id does not exist"
-- (tenant payment details screen). The agency is resolved from the manager profile, as the next statement already intended.
CREATE OR REPLACE FUNCTION public.get_tenant_effective_agency_payment_policy()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_tenant uuid; v_property uuid; v_unit uuid; v_agency uuid; v_manager uuid;
  v_lease uuid; v_property_name text; v_unit_number text; v_policy jsonb;
  v_source_scope text:='none'; v_source_id uuid; v_updated timestamptz; v_due record;
BEGIN
  SELECT tenant_id INTO v_tenant FROM public.user_roles WHERE user_id=auth.uid() AND role='tenant' AND tenant_id IS NOT NULL LIMIT 1;
  IF v_tenant IS NULL THEN RETURN NULL; END IF;

  SELECT l.id,l.property_id,l.unit_id INTO v_lease,v_property,v_unit
  FROM public.leases l
  WHERE l.tenant_id=v_tenant AND l.status IN ('active','Active') AND l.archived_at IS NULL
  ORDER BY l.start_date DESC,l.updated_at DESC LIMIT 1;
  IF v_property IS NULL THEN SELECT t.property_id,t.unit_id INTO v_property,v_unit FROM public.tenants t WHERE t.id=v_tenant; END IF;
  IF v_property IS NULL THEN RETURN NULL; END IF;

  SELECT p.manager_id,p.name INTO v_manager,v_property_name FROM public.properties p WHERE p.id=v_property;
  IF v_agency IS NULL AND v_manager IS NOT NULL THEN SELECT mp.agency_id INTO v_agency FROM public.manager_profiles mp WHERE mp.manager_user_id=v_manager LIMIT 1; END IF;
  IF v_agency IS NULL OR NOT public.agency_property_in_scope(v_agency,v_property) THEN RETURN NULL; END IF;
  SELECT unit_number INTO v_unit_number FROM public.units WHERE id=v_unit;

  -- Tenant projection uses a tenant-visible-only resolver so internal Agency
  -- rules can never leak through most-specific precedence merging.
  v_policy:=public.get_tenant_agency_payment_policy_config_as_of(v_agency,v_property,v_unit,CURRENT_DATE);

  SELECT p.scope_type,p.id,p.updated_at INTO v_source_scope,v_source_id,v_updated
  FROM public.agency_payment_policies p
  WHERE p.agency_id=v_agency AND p.tenant_visible=true
    AND p.status IN ('active','scheduled','superseded')
    AND p.effective_from<=CURRENT_DATE AND (p.effective_to IS NULL OR p.effective_to>=CURRENT_DATE)
    AND ((p.scope_type='agency' AND p.property_id IS NULL AND p.unit_id IS NULL)
      OR (p.scope_type='property' AND p.property_id=v_property AND p.unit_id IS NULL)
      OR (p.scope_type='unit' AND p.unit_id=v_unit AND p.property_id=v_property))
  ORDER BY CASE p.scope_type WHEN 'unit' THEN 1 WHEN 'property' THEN 2 WHEN 'agency' THEN 3 ELSE 4 END,p.effective_from DESC,p.version DESC,p.updated_at DESC LIMIT 1;

  IF v_lease IS NOT NULL THEN
    SELECT * INTO v_due FROM public.get_effective_billing_due_config(v_lease);
  END IF;

  RETURN jsonb_build_object(
    'tenant_id',v_tenant,'property_id',v_property,'unit_id',v_unit,'property_name',v_property_name,'unit_number',v_unit_number,
    'source_scope',COALESCE(v_source_scope,'none'),'policy_id',v_source_id,'policy_configured',(v_source_id IS NOT NULL),
    'policy_config',v_policy,'allowed_payment_methods',COALESCE(v_policy->'allowed_payment_methods','[]'::jsonb),
    'collection_destination',COALESCE(v_policy->>'collection_destination','agency'),
    'tenant_visible',(v_source_id IS NOT NULL),'last_updated',v_updated,
    'billing_due',CASE WHEN v_due IS NULL THEN NULL ELSE to_jsonb(v_due) END
  );
END;
$function$;

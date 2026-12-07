-- 061: SECURITY: refresh_property_occupancy_atomic let ANY authenticated user lock, recompute and read back the full
-- properties row (incl. payment_details, revenue) of any property id; agency_id_for_user disclosed any user's agency id.
-- Both now require the caller to be the service role or authorised for the target (self for agency_id_for_user).

CREATE OR REPLACE FUNCTION public.refresh_property_occupancy_atomic(p_property_id uuid)
 RETURNS properties
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_property public.properties%ROWTYPE;
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role'
     AND (auth.uid() IS NULL OR NOT public.can_access_property(p_property_id, auth.uid())) THEN
    RAISE EXCEPTION 'Not authorised for this property' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_property
  FROM public.properties
  WHERE id = p_property_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Property not found' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.properties p
  SET
    units = (
      SELECT count(*)::numeric
      FROM public.units u
      WHERE u.property_id = p.id
        AND u.status <> 'inactive'
    ),
    occupied = (
      SELECT count(*)::numeric
      FROM public.units u
      WHERE u.property_id = p.id
        AND u.status = 'occupied'
    ),
    revenue = (
      SELECT COALESCE(sum(l.monthly_rent), 0)
      FROM public.leases l
      WHERE l.property_id = p.id
        AND l.status = 'active'
        AND l.archived_at IS NULL
    ),
    updated_at = now()
  WHERE p.id = p_property_id
  RETURNING * INTO v_property;

  RETURN v_property;
END;
$function$;

CREATE OR REPLACE FUNCTION public.agency_id_for_user(p_user_id uuid DEFAULT auth.uid())
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT CASE WHEN auth.role() = 'service_role' OR p_user_id IS NOT DISTINCT FROM auth.uid() THEN COALESCE(
    (SELECT mp.agency_id FROM public.manager_profiles mp WHERE mp.manager_user_id=p_user_id AND mp.agency_id IS NOT NULL LIMIT 1),
    (SELECT a.id FROM public.agencies a WHERE a.manager_id=p_user_id LIMIT 1),
    (SELECT am.agency_id FROM public.agency_members am WHERE am.member_user_id=p_user_id AND am.is_active ORDER BY am.joined_at LIMIT 1)
  ) ELSE NULL END;
$function$;

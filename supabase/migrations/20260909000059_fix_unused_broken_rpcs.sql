-- 059: three RPCs referenced columns that do not exist (auth.sessions.expires_at -> not_after;
-- activity_logs.description -> entity_label; properties.occupied_units -> occupied, numeric -> integer casts).
-- No callers in src today; fixed so they cannot fail when first used.

CREATE OR REPLACE FUNCTION public.get_active_session_count()
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_count integer;
BEGIN
  SELECT COUNT(DISTINCT id)
  INTO v_count
  FROM auth.sessions
  WHERE user_id = auth.uid()
    AND (not_after IS NULL OR not_after > now());

  RETURN v_count;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_recent_activity(p_manager_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, action text, description text, entity_type text, entity_id uuid, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  -- Security validation
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid() 
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_activity_logs') THEN
      RAISE EXCEPTION 'Unauthorized: Cannot access activity logs for manager %', p_manager_id USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN QUERY
  SELECT 
    a.id,
    a.action,
    a.entity_label AS description,
    a.entity_type,
    a.entity_id,
    a.created_at
  FROM activity_logs a
  WHERE a.actor_id = p_manager_id
  ORDER BY a.created_at DESC
  LIMIT p_limit;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_properties_with_tenant_counts(p_manager_id uuid)
 RETURNS TABLE(id uuid, name text, address text, units integer, occupied_units integer, revenue numeric, image_url text, tenant_count bigint, active_tenant_count bigint, occupancy_rate numeric, status text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  -- Security validation
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid() 
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_properties')
       AND NOT EXISTS (
         SELECT 1 FROM public.user_roles 
         WHERE user_id = auth.uid() AND role IN ('webhost', 'platform_admin')
       ) THEN
      RAISE EXCEPTION 'Unauthorized: Manager ID mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN QUERY
  SELECT 
    pr.id,
    pr.name,
    pr.address,
    pr.units::integer,
    pr.occupied::integer,
    pr.revenue,
    pr.image_url,
    COUNT(t.id) as tenant_count,
    COUNT(t.id) FILTER (WHERE t.status = 'active') as active_tenant_count,
    CASE WHEN pr.units > 0 THEN ROUND((pr.occupied::NUMERIC / pr.units) * 100, 1) ELSE 0 END as occupancy_rate,
    pr.status
  FROM properties pr
  LEFT JOIN tenants t ON t.property_id = pr.id
  WHERE pr.manager_id = p_manager_id AND pr.status != 'inactive'
  GROUP BY pr.id, pr.name, pr.address, pr.units, pr.occupied, pr.revenue, pr.image_url, pr.status
  ORDER BY pr.created_at DESC;
END;
$function$;

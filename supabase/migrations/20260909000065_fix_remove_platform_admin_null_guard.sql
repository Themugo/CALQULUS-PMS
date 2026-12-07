-- 065: CRITICAL: remove_platform_admin_atomic compared the caller's admin type with <> 'owner'. For a caller with no
-- platform_admins row that variable is NULL, the whole condition evaluated to NULL (not true) and the guard did not
-- raise: any authenticated user who knew a platform_admins.id could delete that admin (and their webhost role).
-- Fixed with IS DISTINCT FROM so a NULL actor is refused.
CREATE OR REPLACE FUNCTION public.remove_platform_admin_atomic(p_admin_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_actor text; v_target text; v_immutable boolean; v_uid uuid;
BEGIN
  SELECT admin_type INTO v_actor FROM public.platform_admins WHERE user_id=auth.uid() AND NOT suspended;
  SELECT admin_type,is_immutable,user_id INTO v_target,v_immutable,v_uid FROM public.platform_admins WHERE id=p_admin_id FOR UPDATE;
  IF v_actor IS DISTINCT FROM 'owner' OR v_target IS NULL OR COALESCE(v_immutable,false) OR v_target='owner' THEN RAISE EXCEPTION 'Owner permission required and immutable owner cannot be removed'; END IF;
  DELETE FROM public.platform_admins WHERE id=p_admin_id;
  DELETE FROM public.admin_permissions WHERE user_id=v_uid;
  DELETE FROM public.user_roles WHERE user_id=v_uid AND role='webhost';
END; $function$;

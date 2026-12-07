-- 064: SECURITY: save_landlord_team_member_atomic accepted ANY user id: a landlord could grant the 'submanager' role to a
-- tenant/other-portal user and rewrite manager_id on another manager's sub-manager permission row (taking that
-- sub-manager over). Same target rules as provision_submanager_atomic (063).
CREATE OR REPLACE FUNCTION public.save_landlord_team_member_atomic(p_member_user_id uuid, p_member_label text DEFAULT NULL::text, p_assigned_property_ids uuid[] DEFAULT '{}'::uuid[], p_permissions jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_id uuid;
  v_landlord uuid := auth.uid();
  v_member jsonb := coalesce(p_permissions, '{}'::jsonb);
  v_props uuid[] := coalesce(p_assigned_property_ids, '{}');
BEGIN
  IF v_landlord IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_member_user_id IS NULL OR p_member_user_id = v_landlord THEN RAISE EXCEPTION 'Invalid team member'; END IF;
  -- the target must be a fresh account or already this landlord's own team member; never another owner's team member
  -- or an account that belongs to another portal (tenant, landlord, payer, agency, platform staff, approved manager)
  IF EXISTS (SELECT 1 FROM public.manager_submanagers WHERE submanager_user_id = p_member_user_id AND manager_id <> v_landlord)
     OR EXISTS (SELECT 1 FROM public.landlord_team_members WHERE member_user_id = p_member_user_id AND landlord_user_id <> v_landlord) THEN
    RAISE EXCEPTION 'This account already belongs to another team' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = p_member_user_id
             AND (role::text IN ('tenant','landlord','payer','agency','webhost','platform_admin')
                  OR (role::text = 'manager' AND COALESCE(approval_status,'approved') <> 'pending'))) THEN
    RAISE EXCEPTION 'This account already has another role' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.user_roles WHERE user_id = p_member_user_id AND role::text = 'manager' AND approval_status = 'pending';
  DELETE FROM public.manager_profiles WHERE manager_user_id = p_member_user_id AND status = 'pending';
  IF NOT EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.landlord_user_id = v_landlord) THEN
    RAISE EXCEPTION 'Landlord relationship required';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(v_props) x WHERE NOT EXISTS (
    SELECT 1 FROM public.property_landlords pl WHERE pl.landlord_user_id = v_landlord AND pl.property_id = x
  )) THEN RAISE EXCEPTION 'Assigned property is not linked to this landlord'; END IF;

  INSERT INTO public.landlord_team_members (
    landlord_user_id, member_user_id, member_label, assigned_property_ids,
    can_view_properties, can_view_tenants, can_view_leases, can_view_invoices,
    can_view_maintenance, can_view_contracts, can_view_activity_logs,
    can_record_payments, can_edit_tenants, can_manage_maintenance,
    can_create_invoices, can_approve_moveouts, can_send_notices,
    can_upload_documents, restrict_to_assigned_properties
  ) VALUES (
    v_landlord, p_member_user_id, nullif(trim(p_member_label), ''), v_props,
    coalesce((v_member->>'can_view_properties')::boolean, true),
    coalesce((v_member->>'can_view_tenants')::boolean, true),
    coalesce((v_member->>'can_view_leases')::boolean, true),
    coalesce((v_member->>'can_view_invoices')::boolean, true),
    coalesce((v_member->>'can_view_maintenance')::boolean, true),
    coalesce((v_member->>'can_view_contracts')::boolean, false),
    coalesce((v_member->>'can_view_activity_logs')::boolean, false),
    coalesce((v_member->>'can_record_payments')::boolean, false),
    coalesce((v_member->>'can_edit_tenants')::boolean, false),
    coalesce((v_member->>'can_manage_maintenance')::boolean, false),
    coalesce((v_member->>'can_create_invoices')::boolean, false),
    coalesce((v_member->>'can_approve_moveouts')::boolean, false),
    coalesce((v_member->>'can_send_notices')::boolean, false),
    coalesce((v_member->>'can_upload_documents')::boolean, true),
    coalesce((v_member->>'restrict_to_assigned_properties')::boolean, true)
  )
  ON CONFLICT (landlord_user_id, member_user_id) DO UPDATE SET
    member_label = EXCLUDED.member_label,
    assigned_property_ids = EXCLUDED.assigned_property_ids,
    can_view_properties = EXCLUDED.can_view_properties,
    can_view_tenants = EXCLUDED.can_view_tenants,
    can_view_leases = EXCLUDED.can_view_leases,
    can_view_invoices = EXCLUDED.can_view_invoices,
    can_view_maintenance = EXCLUDED.can_view_maintenance,
    can_view_contracts = EXCLUDED.can_view_contracts,
    can_view_activity_logs = EXCLUDED.can_view_activity_logs,
    can_record_payments = EXCLUDED.can_record_payments,
    can_edit_tenants = EXCLUDED.can_edit_tenants,
    can_manage_maintenance = EXCLUDED.can_manage_maintenance,
    can_create_invoices = EXCLUDED.can_create_invoices,
    can_approve_moveouts = EXCLUDED.can_approve_moveouts,
    can_send_notices = EXCLUDED.can_send_notices,
    can_upload_documents = EXCLUDED.can_upload_documents,
    restrict_to_assigned_properties = EXCLUDED.restrict_to_assigned_properties
  RETURNING id INTO v_id;

  INSERT INTO public.manager_submanagers (manager_id, submanager_user_id)
  VALUES (v_landlord, p_member_user_id)
  ON CONFLICT DO NOTHING;

  IF EXISTS (SELECT 1 FROM public.submanager_permissions WHERE submanager_user_id = p_member_user_id) THEN
    UPDATE public.submanager_permissions SET
      manager_id=v_landlord, assigned_property_ids=v_props,
      can_view_properties=coalesce((v_member->>'can_view_properties')::boolean,true),
      can_view_tenants=coalesce((v_member->>'can_view_tenants')::boolean,true),
      can_view_leases=coalesce((v_member->>'can_view_leases')::boolean,true),
      can_view_invoices=coalesce((v_member->>'can_view_invoices')::boolean,true),
      can_view_maintenance=coalesce((v_member->>'can_view_maintenance')::boolean,true),
      can_view_contracts=coalesce((v_member->>'can_view_contracts')::boolean,false),
      can_view_activity_logs=coalesce((v_member->>'can_view_activity_logs')::boolean,false),
      restrict_to_assigned_properties=coalesce((v_member->>'restrict_to_assigned_properties')::boolean,true),
      can_record_payments=coalesce((v_member->>'can_record_payments')::boolean,false),
      can_edit_tenants=coalesce((v_member->>'can_edit_tenants')::boolean,false),
      can_manage_maintenance=coalesce((v_member->>'can_manage_maintenance')::boolean,false),
      can_create_invoices=coalesce((v_member->>'can_create_invoices')::boolean,false),
      can_approve_moveouts=coalesce((v_member->>'can_approve_moveouts')::boolean,false),
      can_send_notices=coalesce((v_member->>'can_send_notices')::boolean,false),
      can_upload_documents=coalesce((v_member->>'can_upload_documents')::boolean,true), updated_at=now()
    WHERE submanager_user_id=p_member_user_id;
  ELSE
    INSERT INTO public.submanager_permissions (manager_id, submanager_user_id, assigned_property_ids,
      can_view_properties, can_view_tenants, can_view_leases, can_view_invoices, can_view_maintenance,
      can_view_contracts, can_view_activity_logs, restrict_to_assigned_properties, can_record_payments,
      can_edit_tenants, can_manage_maintenance, can_create_invoices, can_approve_moveouts, can_send_notices, can_upload_documents)
    VALUES (v_landlord,p_member_user_id,v_props,
      coalesce((v_member->>'can_view_properties')::boolean,true),coalesce((v_member->>'can_view_tenants')::boolean,true),
      coalesce((v_member->>'can_view_leases')::boolean,true),coalesce((v_member->>'can_view_invoices')::boolean,true),
      coalesce((v_member->>'can_view_maintenance')::boolean,true),coalesce((v_member->>'can_view_contracts')::boolean,false),
      coalesce((v_member->>'can_view_activity_logs')::boolean,false),coalesce((v_member->>'restrict_to_assigned_properties')::boolean,true),
      coalesce((v_member->>'can_record_payments')::boolean,false),coalesce((v_member->>'can_edit_tenants')::boolean,false),
      coalesce((v_member->>'can_manage_maintenance')::boolean,false),coalesce((v_member->>'can_create_invoices')::boolean,false),
      coalesce((v_member->>'can_approve_moveouts')::boolean,false),coalesce((v_member->>'can_send_notices')::boolean,false),
      coalesce((v_member->>'can_upload_documents')::boolean,true));
  END IF;

  DELETE FROM public.submanager_property_assignments
   WHERE manager_id = v_landlord AND submanager_user_id = p_member_user_id;
  INSERT INTO public.submanager_property_assignments (manager_id, property_id, submanager_user_id)
  SELECT v_landlord, x, p_member_user_id FROM unnest(v_props) x;

  INSERT INTO public.user_roles (user_id, role, approval_status, tenant_id)
  VALUES (p_member_user_id, 'submanager', 'approved', NULL)
  ON CONFLICT (user_id, role) DO UPDATE SET approval_status = 'approved';
  RETURN v_id;
END;
$function$;

-- 063: SECURITY: provision_submanager_atomic accepted ANY user id. An approved manager could attach a tenant/landlord/other
-- manager as their sub-manager (changing that user's resolved role) or overwrite another manager's sub-manager permissions
-- (permissions are unique per sub-manager user). Now the target must be a fresh account or already this manager's own
-- sub-manager. The placeholder pending 'manager' role/profile created by the signup trigger is removed so the new
-- sub-manager does not resolve to a pending manager nor appear in the webhost approval queue.
CREATE OR REPLACE FUNCTION public.provision_submanager_atomic(p_submanager_user_id uuid, p_permissions jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_manager uuid:=auth.uid(); v_id uuid;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM user_roles WHERE user_id=v_manager AND role='manager' AND COALESCE(approval_status,'approved')='approved') THEN RAISE EXCEPTION 'Manager authorization required'; END IF;
 IF p_submanager_user_id IS NULL OR p_submanager_user_id = v_manager THEN RAISE EXCEPTION 'Invalid sub-manager account' USING ERRCODE='22023'; END IF;
 -- the target must be a fresh account or already this manager's own sub-manager; never another manager's or another portal's user
 IF EXISTS (SELECT 1 FROM manager_submanagers WHERE submanager_user_id=p_submanager_user_id AND manager_id<>v_manager) THEN
   RAISE EXCEPTION 'This account already belongs to another manager' USING ERRCODE='42501'; END IF;
 IF EXISTS (SELECT 1 FROM user_roles WHERE user_id=p_submanager_user_id
            AND (role::text IN ('tenant','landlord','payer','agency','webhost','platform_admin')
                 OR (role::text='manager' AND COALESCE(approval_status,'approved')<>'pending'))) THEN
   RAISE EXCEPTION 'This account already has another role' USING ERRCODE='42501'; END IF;
 -- drop the placeholder pending manager role/profile the signup trigger gives every new account
 DELETE FROM user_roles WHERE user_id=p_submanager_user_id AND role::text='manager' AND approval_status='pending';
 DELETE FROM manager_profiles WHERE manager_user_id=p_submanager_user_id AND status='pending';
 INSERT INTO user_roles(user_id,role,approval_status) VALUES(p_submanager_user_id,'submanager','approved') ON CONFLICT (user_id,role) DO UPDATE SET approval_status='approved';
 INSERT INTO manager_submanagers(manager_id,submanager_user_id) VALUES(v_manager,p_submanager_user_id) ON CONFLICT DO NOTHING;
 INSERT INTO submanager_permissions(manager_id,submanager_user_id,can_view_properties,can_view_tenants,can_view_leases,can_view_invoices,can_view_maintenance,can_view_contracts,can_view_activity_logs,restrict_to_assigned_properties)
 VALUES(v_manager,p_submanager_user_id,COALESCE((p_permissions->>'can_view_properties')::boolean,true),COALESCE((p_permissions->>'can_view_tenants')::boolean,true),COALESCE((p_permissions->>'can_view_leases')::boolean,true),COALESCE((p_permissions->>'can_view_invoices')::boolean,true),COALESCE((p_permissions->>'can_view_maintenance')::boolean,true),COALESCE((p_permissions->>'can_view_contracts')::boolean,true),COALESCE((p_permissions->>'can_view_activity_logs')::boolean,false),COALESCE((p_permissions->>'restrict_to_assigned_properties')::boolean,false)) ON CONFLICT (submanager_user_id) DO UPDATE SET can_view_properties=EXCLUDED.can_view_properties,can_view_tenants=EXCLUDED.can_view_tenants,can_view_leases=EXCLUDED.can_view_leases,can_view_invoices=EXCLUDED.can_view_invoices,can_view_maintenance=EXCLUDED.can_view_maintenance,can_view_contracts=EXCLUDED.can_view_contracts,can_view_activity_logs=EXCLUDED.can_view_activity_logs,restrict_to_assigned_properties=EXCLUDED.restrict_to_assigned_properties,updated_at=now() WHERE submanager_permissions.manager_id=EXCLUDED.manager_id;
 SELECT id INTO v_id FROM manager_submanagers WHERE manager_id=v_manager AND submanager_user_id=p_submanager_user_id; RETURN v_id;
END $function$;

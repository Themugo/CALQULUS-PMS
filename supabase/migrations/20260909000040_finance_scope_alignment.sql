-- Migration 040 (approved by owner 2026-11-26). Not yet applied to any live database.
-- Fixes Phase 2 defect D3 (B1): finance_scope_manager_id() trusted submanager_permissions flags while RLS trusts
-- submanager_property_assignments. Portfolio-level money (owner clients, ageing, approvals) is only returned to a
-- sub-manager who has can_view_invoices, is not restricted, AND is assigned to EVERY property of the manager.
-- Anything less returns NULL, so the callers raise 'Manager financial access denied'.
CREATE OR REPLACE FUNCTION public.finance_scope_manager_id() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN NULL
    WHEN EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id=auth.uid() AND ur.role IN ('manager','agency')) THEN auth.uid()
    ELSE (
      SELECT sp.manager_id FROM public.submanager_permissions sp
      WHERE sp.submanager_user_id=auth.uid()
        AND sp.can_view_invoices
        AND NOT COALESCE(sp.restrict_to_assigned_properties,false)
        AND EXISTS (SELECT 1 FROM public.properties p WHERE p.manager_id=sp.manager_id)
        AND NOT EXISTS (
          SELECT 1 FROM public.properties p
          WHERE p.manager_id=sp.manager_id
            AND NOT EXISTS (SELECT 1 FROM public.submanager_property_assignments a
                            WHERE a.submanager_user_id=sp.submanager_user_id AND a.property_id=p.id))
      LIMIT 1)
  END
$$;
REVOKE ALL ON FUNCTION public.finance_scope_manager_id() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.finance_scope_manager_id() TO authenticated,service_role;

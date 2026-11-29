-- Migration 045 (found in Phase 2 sweep 2026-11-28). Not yet applied to any live database.
-- DEFECT: submanager_reads_assigned_maintenance matched maintenance_requests to properties by free-text NAME with
-- no manager check, so a sub-manager of manager A could read manager B's maintenance request whenever B's
-- property_name equalled the name of any property A assigned to them (reproduced on a scratch DB).
-- FIX: require the same manager on the assignment, the property and the request, and prefer property_id
-- (populated by migration 043); the name match is kept only for rows without property_id, and only against
-- the same manager's assigned property.
DROP POLICY IF EXISTS submanager_reads_assigned_maintenance ON public.maintenance_requests;
CREATE POLICY submanager_reads_assigned_maintenance ON public.maintenance_requests
  FOR SELECT USING (
    EXISTS (
      SELECT 1
      FROM public.submanager_property_assignments spa
      JOIN public.submanager_permissions sp ON sp.submanager_user_id = spa.submanager_user_id
      JOIN public.properties p ON p.id = spa.property_id
      WHERE spa.submanager_user_id = auth.uid()
        AND sp.can_view_maintenance = true
        AND spa.manager_id = maintenance_requests.manager_id
        AND p.manager_id = maintenance_requests.manager_id
        AND (
          maintenance_requests.property_id = spa.property_id
          OR (maintenance_requests.property_id IS NULL AND p.name = maintenance_requests.property_name)
        )
    )
  );

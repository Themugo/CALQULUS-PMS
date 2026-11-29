-- Migration 046 (found in Phase 2 sweep 2026-11-28). Not yet applied to any live database.
-- DEFECT: can_manage_property_scope(manager_id) returned TRUE for ANY row in manager_submanagers, ignoring the
-- sub-manager's permissions and property assignments. It gates 33 finance, governance and operations tables, several
-- with FOR ALL, so a sub-manager with NO permissions could read the ledger and payout batches and WRITE treasury
-- control settings, budgets, commitments and vendors (reproduced on a scratch DB: INSERT into treasury_control_settings).
-- FIX (deny by default):
--   * can_manage_property_scope(): manager themself, or a sub-manager who passes finance_scope_manager_id() (migration 040:
--     can_view_invoices, unrestricted, assigned to every property). Used by finance/governance tables (read only for subs).
--   * can_read_operations_scope(): manager, or an UNRESTRICTED sub-manager with can_view_maintenance.
--   * can_write_operations_scope(): manager, or an UNRESTRICTED sub-manager with can_manage_maintenance.
--   * Finance FOR ALL policies become manager-only plus a separate read policy for the finance-scope sub-manager.
-- Restricted (property-assigned) sub-managers lose access to these portfolio-level tables; they keep property-level tables
-- (maintenance_requests, work_orders, invoices, tenants...) which have their own assignment-based policies.

CREATE OR REPLACE FUNCTION public.is_manager_self(p_manager_id uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT auth.uid() IS NOT NULL AND auth.uid() = p_manager_id AND EXISTS (
    SELECT 1 FROM public.user_roles ur WHERE ur.user_id=auth.uid() AND ur.role='manager' AND ur.approval_status='approved')
$$;

CREATE OR REPLACE FUNCTION public.can_manage_property_scope(p_manager_id uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT public.is_manager_self(p_manager_id)
      OR (EXISTS (SELECT 1 FROM public.manager_submanagers ms WHERE ms.manager_id=p_manager_id AND ms.submanager_user_id=auth.uid())
          AND public.finance_scope_manager_id() IS NOT DISTINCT FROM p_manager_id AND p_manager_id IS NOT NULL)
$$;

CREATE OR REPLACE FUNCTION public.can_read_operations_scope(p_manager_id uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT public.is_manager_self(p_manager_id) OR EXISTS (
    SELECT 1 FROM public.manager_submanagers ms
    JOIN public.submanager_permissions sp ON sp.submanager_user_id=ms.submanager_user_id AND sp.manager_id=ms.manager_id
    WHERE ms.manager_id=p_manager_id AND ms.submanager_user_id=auth.uid()
      AND sp.can_view_maintenance AND NOT COALESCE(sp.restrict_to_assigned_properties,false))
$$;

CREATE OR REPLACE FUNCTION public.can_write_operations_scope(p_manager_id uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT public.is_manager_self(p_manager_id) OR EXISTS (
    SELECT 1 FROM public.manager_submanagers ms
    JOIN public.submanager_permissions sp ON sp.submanager_user_id=ms.submanager_user_id AND sp.manager_id=ms.manager_id
    WHERE ms.manager_id=p_manager_id AND ms.submanager_user_id=auth.uid()
      AND sp.can_manage_maintenance AND NOT COALESCE(sp.restrict_to_assigned_properties,false))
$$;

REVOKE ALL ON FUNCTION public.is_manager_self(uuid), public.can_read_operations_scope(uuid), public.can_write_operations_scope(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_manager_self(uuid), public.can_read_operations_scope(uuid), public.can_write_operations_scope(uuid) TO authenticated, service_role;

DROP POLICY IF EXISTS "maintenance_asset_assessments_manager_scope" ON public.maintenance_asset_condition_assessments;
CREATE POLICY "maintenance_asset_assessments_manager_scope" ON public.maintenance_asset_condition_assessments FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "maintenance_assets_manager_scope" ON public.maintenance_assets;
CREATE POLICY "maintenance_assets_manager_scope" ON public.maintenance_assets FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "maintenance_preventive_plans_manager_select" ON public.maintenance_preventive_plans;
CREATE POLICY "maintenance_preventive_plans_manager_select" ON public.maintenance_preventive_plans FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "maintenance_preventive_runs_manager_select" ON public.maintenance_preventive_runs;
CREATE POLICY "maintenance_preventive_runs_manager_select" ON public.maintenance_preventive_runs FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "property_compliance_requirements_manager_scope" ON public.property_compliance_requirements;
CREATE POLICY "property_compliance_requirements_manager_scope" ON public.property_compliance_requirements FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "property_inspection_findings_manager_scope" ON public.property_inspection_findings;
CREATE POLICY "property_inspection_findings_manager_scope" ON public.property_inspection_findings FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "property_inspection_programs_manager_scope" ON public.property_inspection_programs;
CREATE POLICY "property_inspection_programs_manager_scope" ON public.property_inspection_programs FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "property_inspection_runs_manager_scope" ON public.property_inspection_runs;
CREATE POLICY "property_inspection_runs_manager_scope" ON public.property_inspection_runs FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "property_risk_register_manager_scope" ON public.property_risk_register;
CREATE POLICY "property_risk_register_manager_scope" ON public.property_risk_register FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "property_safety_certificates_manager_scope" ON public.property_safety_certificates;
CREATE POLICY "property_safety_certificates_manager_scope" ON public.property_safety_certificates FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
DROP POLICY IF EXISTS "management_vendors_manager_scope" ON public.management_vendors;
CREATE POLICY "management_vendors_manager_scope_select" ON public.management_vendors FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
CREATE POLICY "management_vendors_manager_scope_insert" ON public.management_vendors FOR INSERT TO authenticated WITH CHECK (public.can_write_operations_scope(manager_id));
CREATE POLICY "management_vendors_manager_scope_update" ON public.management_vendors FOR UPDATE TO authenticated USING (public.can_write_operations_scope(manager_id)) WITH CHECK (public.can_write_operations_scope(manager_id));
CREATE POLICY "management_vendors_manager_scope_delete" ON public.management_vendors FOR DELETE TO authenticated USING (public.can_write_operations_scope(manager_id));
DROP POLICY IF EXISTS "vendor_contracts_manager_scope" ON public.vendor_contracts;
CREATE POLICY "vendor_contracts_manager_scope_select" ON public.vendor_contracts FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
CREATE POLICY "vendor_contracts_manager_scope_insert" ON public.vendor_contracts FOR INSERT TO authenticated WITH CHECK (public.can_write_operations_scope(manager_id));
CREATE POLICY "vendor_contracts_manager_scope_update" ON public.vendor_contracts FOR UPDATE TO authenticated USING (public.can_write_operations_scope(manager_id)) WITH CHECK (public.can_write_operations_scope(manager_id));
CREATE POLICY "vendor_contracts_manager_scope_delete" ON public.vendor_contracts FOR DELETE TO authenticated USING (public.can_write_operations_scope(manager_id));
DROP POLICY IF EXISTS "vendor_performance_manager_scope" ON public.vendor_performance_reviews;
CREATE POLICY "vendor_performance_manager_scope_select" ON public.vendor_performance_reviews FOR SELECT TO authenticated USING (public.can_read_operations_scope(manager_id));
CREATE POLICY "vendor_performance_manager_scope_insert" ON public.vendor_performance_reviews FOR INSERT TO authenticated WITH CHECK (public.can_write_operations_scope(manager_id));
CREATE POLICY "vendor_performance_manager_scope_update" ON public.vendor_performance_reviews FOR UPDATE TO authenticated USING (public.can_write_operations_scope(manager_id)) WITH CHECK (public.can_write_operations_scope(manager_id));
CREATE POLICY "vendor_performance_manager_scope_delete" ON public.vendor_performance_reviews FOR DELETE TO authenticated USING (public.can_write_operations_scope(manager_id));
DROP POLICY IF EXISTS "expense_commitments_manager_scope" ON public.expense_commitments;
CREATE POLICY "expense_commitments_manager_scope" ON public.expense_commitments FOR ALL TO authenticated USING (public.is_manager_self(manager_id)) WITH CHECK (public.is_manager_self(manager_id));
CREATE POLICY "expense_commitments_manager_scope_staff_read" ON public.expense_commitments FOR SELECT TO authenticated USING (public.can_manage_property_scope(manager_id));
DROP POLICY IF EXISTS "Managers manage management budgets" ON public.management_budgets;
CREATE POLICY "Managers manage management budgets" ON public.management_budgets FOR ALL TO public USING (public.is_manager_self(manager_id)) WITH CHECK (public.is_manager_self(manager_id));
CREATE POLICY "Managers manage management budgets_staff_read" ON public.management_budgets FOR SELECT TO public USING (public.can_manage_property_scope(manager_id));
DROP POLICY IF EXISTS "treasury_control_settings_manager_scope" ON public.treasury_control_settings;
CREATE POLICY "treasury_control_settings_manager_scope" ON public.treasury_control_settings FOR ALL TO public USING (public.is_manager_self(manager_id)) WITH CHECK (public.is_manager_self(manager_id));
CREATE POLICY "treasury_control_settings_manager_scope_staff_read" ON public.treasury_control_settings FOR SELECT TO public USING (public.can_manage_property_scope(manager_id));
DROP POLICY IF EXISTS "Managers manage management budget lines" ON public.management_budget_lines;
CREATE POLICY "Managers manage management budget lines" ON public.management_budget_lines FOR ALL TO public USING (EXISTS (SELECT 1 FROM public.management_budgets b WHERE b.id = management_budget_lines.budget_id AND public.is_manager_self(b.manager_id))) WITH CHECK (EXISTS (SELECT 1 FROM public.management_budgets b WHERE b.id = management_budget_lines.budget_id AND public.is_manager_self(b.manager_id)));
CREATE POLICY "Managers manage management budget lines_staff_read" ON public.management_budget_lines FOR SELECT TO public USING (EXISTS (SELECT 1 FROM public.management_budgets b WHERE b.id = management_budget_lines.budget_id AND public.can_manage_property_scope(b.manager_id)));

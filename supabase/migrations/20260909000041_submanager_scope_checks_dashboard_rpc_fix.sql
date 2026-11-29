-- Migration 041 (approved by owner 2026-11-26). Not yet applied to any live database.
-- Aligns sub-manager property checks in the 039 functions with submanager_property_assignments (the RLS source of truth),
-- and fixes get_manager_dashboard_stats referencing the non-existent deposit_refunds.manager_id column.

CREATE OR REPLACE FUNCTION public.request_invoice_adjustment_atomic(p_invoice_id uuid, p_type text, p_amount numeric, p_reason text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v public.invoices%ROWTYPE; sp public.submanager_permissions%ROWTYPE; r public.invoice_adjustment_requests%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='28000'; END IF;
  IF p_type NOT IN ('waive_penalty','discount','write_off') THEN RAISE EXCEPTION 'Invalid adjustment type' USING ERRCODE='22023'; END IF;
  IF char_length(btrim(COALESCE(p_reason,''))) < 5 THEN RAISE EXCEPTION 'A reason of at least 5 characters is required' USING ERRCODE='22023'; END IF;
  IF COALESCE(p_amount,0) <= 0 THEN RAISE EXCEPTION 'Amount must be positive' USING ERRCODE='22023'; END IF;
  SELECT * INTO v FROM public.invoices WHERE id=p_invoice_id;
  IF v.id IS NULL THEN RAISE EXCEPTION 'Invoice not found' USING ERRCODE='P0002'; END IF;
  IF v.manager_id = auth.uid() THEN RAISE EXCEPTION 'You own this invoice: apply the adjustment directly' USING ERRCODE='55000'; END IF;
  SELECT * INTO sp FROM public.submanager_permissions WHERE submanager_user_id=auth.uid() AND manager_id=v.manager_id LIMIT 1;
  IF sp.id IS NULL OR NOT (sp.can_create_invoices OR sp.can_record_payments) THEN RAISE EXCEPTION 'You may not request adjustments on this invoice' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.submanager_property_assignments a WHERE a.submanager_user_id=auth.uid() AND a.manager_id=v.manager_id AND a.property_id=v.property_id) THEN RAISE EXCEPTION 'Invoice is outside your assigned properties' USING ERRCODE='42501'; END IF;
  IF v.status NOT IN ('pending','overdue','partially_paid') THEN RAISE EXCEPTION 'Only open invoices can be adjusted (status: %)', v.status USING ERRCODE='55000'; END IF;
  IF round(p_amount,2) > round(COALESCE(v.balance_due,0),2) THEN RAISE EXCEPTION 'Amount exceeds the outstanding balance (%)', round(COALESCE(v.balance_due,0),2) USING ERRCODE='22003'; END IF;
  INSERT INTO public.invoice_adjustment_requests(invoice_id,tenant_id,property_id,manager_id,adjustment_type,amount,reason,requested_by)
  VALUES (v.id,v.tenant_id,v.property_id,v.manager_id,p_type,round(p_amount,2),btrim(p_reason),auth.uid()) RETURNING * INTO r;
  RETURN jsonb_build_object('success',true,'request_id',r.id,'status','pending');
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'A request of this type is already waiting on this invoice' USING ERRCODE='23505';
END $$;

CREATE OR REPLACE FUNCTION public.submit_manager_payment_evidence_atomic(p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v public.invoices%ROWTYPE; sp public.submanager_permissions%ROWTYPE; e public.manager_payment_evidence%ROWTYPE; amt numeric;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='28000'; END IF;
  SELECT * INTO v FROM public.invoices WHERE id=NULLIF(p_payload->>'invoice_id','')::uuid;
  IF v.id IS NULL THEN RAISE EXCEPTION 'Invoice not found' USING ERRCODE='P0002'; END IF;
  IF v.manager_id <> auth.uid() THEN
    SELECT * INTO sp FROM public.submanager_permissions WHERE submanager_user_id=auth.uid() AND manager_id=v.manager_id LIMIT 1;
    IF sp.id IS NULL OR NOT sp.can_record_payments THEN RAISE EXCEPTION 'You may not record payments on this invoice' USING ERRCODE='42501'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.submanager_property_assignments a WHERE a.submanager_user_id=auth.uid() AND a.manager_id=v.manager_id AND a.property_id=v.property_id) THEN RAISE EXCEPTION 'Invoice is outside your assigned properties' USING ERRCODE='42501'; END IF;
  END IF;
  IF v.status NOT IN ('pending','overdue','partially_paid') THEN RAISE EXCEPTION 'Only open invoices can receive payment (status: %)', v.status USING ERRCODE='55000'; END IF;
  amt := round(COALESCE(NULLIF(p_payload->>'amount','')::numeric,0),2);
  IF amt <= 0 THEN RAISE EXCEPTION 'Amount must be positive' USING ERRCODE='22023'; END IF;
  IF NULLIF(btrim(COALESCE(p_payload->>'payment_method','')),'') IS NULL THEN RAISE EXCEPTION 'Payment method is required' USING ERRCODE='22023'; END IF;
  INSERT INTO public.manager_payment_evidence(manager_id,property_id,tenant_id,invoice_id,reported_amount,payment_date,payment_method,reference,payer_name,proof_url,notes,created_by)
  VALUES (v.manager_id,v.property_id,v.tenant_id,v.id,amt,COALESCE(NULLIF(p_payload->>'payment_date','')::date,current_date),btrim(p_payload->>'payment_method'),
          NULLIF(btrim(COALESCE(p_payload->>'reference','')),''),NULLIF(btrim(COALESCE(p_payload->>'payer_name','')),''),NULLIF(btrim(COALESCE(p_payload->>'proof_url','')),''),NULLIF(btrim(COALESCE(p_payload->>'notes','')),''),auth.uid())
  RETURNING * INTO e;
  RETURN jsonb_build_object('ok',true,'evidence_id',e.id,'status','pending');
EXCEPTION
  WHEN unique_violation THEN RAISE EXCEPTION 'This payment reference has already been submitted' USING ERRCODE='23505';
  WHEN check_violation THEN RAISE EXCEPTION 'Give a payment reference or attach proof' USING ERRCODE='23514';
END $$;

REVOKE ALL ON FUNCTION public.request_invoice_adjustment_atomic(uuid,text,numeric,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.request_invoice_adjustment_atomic(uuid,text,numeric,text) TO authenticated;
REVOKE ALL ON FUNCTION public.submit_manager_payment_evidence_atomic(jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.submit_manager_payment_evidence_atomic(jsonb) TO authenticated;

-- get_manager_dashboard_stats (body copied from 20260905000003 with only the deposit_refunds clause changed)
-- Follow-up to 20260905000001_dashboard_arrears_partially_paid_fix.sql.
--
-- That migration widened arrears_total to SUM(balance_due) across both
-- 'overdue' and 'partially_paid' invoices, but balance_due is a nullable
-- column: a row where it is NULL contributes $0 to the SUM instead of
-- falling back to the invoice's amount. Every JS-side equivalent of this
-- same fix (dashboardStats.ts's sumArrears, useAgencyPortfolio.ts,
-- portfolioUnits.ts, PropertyBillingTab.tsx) already does
-- `balance_due ?? amount` for exactly this reason — this migration brings
-- the SQL aggregate in line with that same null-safety.
--
-- Every other clause is unchanged from 20260905000001.

CREATE OR REPLACE FUNCTION public.get_manager_dashboard_stats(p_manager_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result JSONB;
  v_start_date DATE := DATE_TRUNC('month', CURRENT_DATE);
  v_end_date DATE := (DATE_TRUNC('month', CURRENT_DATE) + INTERVAL '1 month' - INTERVAL '1 day')::date;
  v_prev_start_date DATE := DATE_TRUNC('month', CURRENT_DATE - INTERVAL '1 month');
  v_expected NUMERIC;
BEGIN
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid()
       AND NOT EXISTS (
         SELECT 1 FROM public.manager_submanagers
         WHERE submanager_user_id = auth.uid() AND manager_id = p_manager_id
       )
       AND NOT EXISTS (
         SELECT 1 FROM public.user_roles
         WHERE user_id = auth.uid() AND role IN ('webhost', 'platform_admin')
       ) THEN
      RAISE EXCEPTION 'Unauthorized: Manager ID mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT COALESCE(SUM(amount), 0)
    INTO v_expected
    FROM invoices
    WHERE manager_id = p_manager_id
      AND due_date >= v_start_date
      AND due_date <= v_end_date;

  IF v_expected = 0 THEN
    SELECT COALESCE(SUM(monthly_rent), 0)
      INTO v_expected
      FROM leases
      WHERE manager_id = p_manager_id AND status = 'active';
  END IF;

  SELECT jsonb_build_object(
    'total_tenants', (
      SELECT COUNT(*) FROM tenants WHERE manager_id = p_manager_id
    ),
    'active_tenants', (
      SELECT COUNT(*) FROM tenants WHERE manager_id = p_manager_id AND status = 'active'
    ),
    'inactive_tenants', (
      SELECT COUNT(*) FROM tenants WHERE manager_id = p_manager_id AND status = 'inactive'
    ),
    'new_tenants_this_month', (
      SELECT COUNT(*) FROM tenants WHERE manager_id = p_manager_id AND created_at >= v_start_date
    ),
    'total_properties', (
      SELECT COUNT(*) FROM properties WHERE manager_id = p_manager_id
    ),
    'total_units', COALESCE((
      SELECT SUM(units) FROM properties WHERE manager_id = p_manager_id
    ), 0),
    'occupied_units', COALESCE((
      SELECT SUM(occupied) FROM properties WHERE manager_id = p_manager_id
    ), 0),
    'revenue_mtd', COALESCE((
      SELECT SUM(amount)
      FROM invoices
      WHERE manager_id = p_manager_id
        AND status = 'paid'
        AND paid_date >= v_start_date
    ), 0),
    'revenue_prev_month', COALESCE((
      SELECT SUM(amount)
      FROM invoices
      WHERE manager_id = p_manager_id
        AND status = 'paid'
        AND paid_date >= v_prev_start_date
        AND paid_date < v_start_date
    ), 0),
    'expected_rent', v_expected,
    'pending_invoices', (
      SELECT COUNT(*) FROM invoices WHERE manager_id = p_manager_id AND status = 'pending'
    ),
    'overdue_invoices', (
      SELECT COUNT(*) FROM invoices WHERE manager_id = p_manager_id AND status = 'overdue'
    ),
    'arrears_total', COALESCE((
      SELECT SUM(COALESCE(balance_due, amount))
      FROM invoices
      WHERE manager_id = p_manager_id AND status IN ('overdue', 'partially_paid')
    ), 0),
    'active_leases', (
      SELECT COUNT(*) FROM leases WHERE manager_id = p_manager_id AND status = 'active'
    ),
    'expiring_leases_30d', (
      SELECT COUNT(*) FROM leases
      WHERE manager_id = p_manager_id
        AND status = 'active'
        AND end_date <= CURRENT_DATE + INTERVAL '30 days'
    ),
    'open_maintenance', (
      SELECT COUNT(*) FROM maintenance_requests
      WHERE manager_id = p_manager_id AND status IN ('open', 'pending', 'in_progress')
    ),
    'urgent_maintenance', (
      SELECT COUNT(*) FROM maintenance_requests
      WHERE manager_id = p_manager_id
        AND status IN ('open', 'pending', 'in_progress')
        AND priority IN ('high', 'urgent')
    ),
    'pending_deposit_refunds', (
      SELECT COUNT(*) FROM deposit_refunds dr
      WHERE dr.tenant_id IN (SELECT t.id FROM tenants t WHERE t.manager_id = p_manager_id) AND dr.status = 'pending'
    )
  ) INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_manager_dashboard_stats(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_manager_dashboard_stats(UUID) TO authenticated, service_role;

COMMENT ON FUNCTION public.get_manager_dashboard_stats IS
  'Single-call manager dashboard stats. Occupancy uses properties.occupied. arrears_total includes partially_paid balances with a balance_due-null fallback to amount (20260905000002).';

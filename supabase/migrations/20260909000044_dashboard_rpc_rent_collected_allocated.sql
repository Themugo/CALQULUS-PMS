-- Migration 044 (owner asked for full reconciliation sweep 2026-11-27). Not yet applied to any live database.
-- Rent collected = amount actually applied to invoices (allocated_amount); advance/overpayment credit and failed or
-- pending payments are excluded. Falls back to amount - credit_amount for rows without allocated_amount. No schema change.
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
      SELECT SUM(COALESCE(pt.allocated_amount, pt.amount - COALESCE(pt.credit_amount,0))) FROM payment_transactions pt
      WHERE pt.manager_id = p_manager_id AND pt.status = 'completed'
        AND (COALESCE(pt.completed_at, pt.created_at) AT TIME ZONE 'Africa/Nairobi')::date >= v_start_date
    ), 0),
    'revenue_prev_month', COALESCE((
      SELECT SUM(COALESCE(pt.allocated_amount, pt.amount - COALESCE(pt.credit_amount,0))) FROM payment_transactions pt
      WHERE pt.manager_id = p_manager_id AND pt.status = 'completed'
        AND (COALESCE(pt.completed_at, pt.created_at) AT TIME ZONE 'Africa/Nairobi')::date >= v_prev_start_date
        AND (COALESCE(pt.completed_at, pt.created_at) AT TIME ZONE 'Africa/Nairobi')::date < v_start_date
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


-- Today strip: same definition of rent collected (applied to invoices, excludes advance credit)
CREATE OR REPLACE FUNCTION public.get_manager_today_strip()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE
  v uuid := public.finance_scope_manager_id();
  today date := (now() AT TIME ZONE 'Africa/Nairobi')::date;
  since date; clients jsonb; held numeric:=0; fee numeric:=0; q jsonb; c jsonb;
BEGIN
  IF v IS NULL THEN RAISE EXCEPTION 'Manager financial access denied' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(min(pl.created_at)::date,today) INTO since FROM public.property_landlords pl WHERE pl.manager_id=v;
  clients := public._client_money_core(v,NULL,since,today,NULL)->'clients';
  FOR c IN SELECT * FROM jsonb_array_elements(COALESCE(clients,'[]'::jsonb)) LOOP
    held := held + GREATEST((c->>'payable_to_landlord')::numeric - (c->>'paid_out')::numeric, 0);
    fee  := fee + (c->>'agency_fee')::numeric;
  END LOOP;
  q := public._approvals_core(v,NULL);
  RETURN jsonb_build_object(
    'as_of',today,
    'collected_today',COALESCE((SELECT round(SUM(COALESCE(p.allocated_amount, p.amount - COALESCE(p.credit_amount,0))),2) FROM public.payments p JOIN public.properties pr ON pr.id=p.property_id
        WHERE pr.manager_id=v AND p.status='completed' AND (COALESCE(p.completed_at,p.created_at) AT TIME ZONE 'Africa/Nairobi')::date=today),0),
    'collected_month',COALESCE((SELECT round(SUM(COALESCE(p.allocated_amount, p.amount - COALESCE(p.credit_amount,0))),2) FROM public.payments p JOIN public.properties pr ON pr.id=p.property_id
        WHERE pr.manager_id=v AND p.status='completed' AND date_trunc('month',COALESCE(p.completed_at,p.created_at) AT TIME ZONE 'Africa/Nairobi')=date_trunc('month',today::timestamp)),0),
    'overdue_amount',COALESCE((SELECT round(SUM(i.balance_due),2) FROM public.invoices i
        WHERE i.manager_id=v AND i.balance_due>0 AND i.due_date<today AND i.status NOT IN ('paid','cancelled','forgiven','refunded','failed')),0),
    'held_for_owners',round(held,2),
    'fee_earned',round(fee,2),
    'waiting_count',jsonb_array_length(q->'manager_evidence')+jsonb_array_length(q->'adjustments')+jsonb_array_length(q->'payouts')+jsonb_array_length(q->'notices'),
    'vacant_units',COALESCE((SELECT count(*) FROM public.units u JOIN public.properties pr ON pr.id=u.property_id WHERE pr.manager_id=v AND u.status='vacant'),0)
  );
END $$;

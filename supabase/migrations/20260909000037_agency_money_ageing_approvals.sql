-- Agency money layer: payout lifecycle for the agency role, per-client money (held vs fees), arrears ageing, approvals queue.
-- The agency role was rejected by the payout RPCs even though agency users own their rows; this lets them run payouts.

CREATE OR REPLACE FUNCTION public.transition_payout_request_atomic(p_payout_id uuid, p_target_status text, p_payment_method text DEFAULT NULL::text, p_payment_reference text DEFAULT NULL::text, p_payment_proof_url text DEFAULT NULL::text, p_rejection_reason text DEFAULT NULL::text, p_management_fee_pct numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_p public.payout_requests%ROWTYPE;
  v_manager uuid;
  v_net numeric;
  v_bank jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE='28000'; END IF;
  SELECT * INTO v_p FROM public.payout_requests WHERE id = p_payout_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Payout request not found'; END IF;

  SELECT role INTO v_role FROM public.user_roles WHERE user_id = v_uid LIMIT 1;
  IF v_role = 'submanager' THEN
    SELECT manager_id INTO v_manager FROM public.manager_submanagers WHERE submanager_user_id = v_uid LIMIT 1;
  ELSE
    v_manager := v_uid;
  END IF;

  IF v_role = 'landlord' THEN
    IF v_p.landlord_user_id <> v_uid OR p_target_status <> 'rejected' THEN
      RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501';
    END IF;
  ELSIF v_role IN ('manager','submanager','agency') THEN
    IF v_p.manager_id IS DISTINCT FROM v_manager THEN
      RAISE EXCEPTION 'Payout is outside caller portfolio' USING ERRCODE='42501';
    END IF;
  ELSIF v_role = 'webhost' THEN
    IF COALESCE(v_p.recipient_type, 'manager') <> 'webhost' THEN
      RAISE EXCEPTION 'Payout is not routed to the platform' USING ERRCODE='42501';
    END IF;
  ELSE
    RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501';
  END IF;

  IF p_target_status = 'approved' AND v_p.status = 'pending' THEN
    IF v_role NOT IN ('manager','submanager','agency','webhost') THEN RAISE EXCEPTION 'Only an administrator can approve payouts' USING ERRCODE='42501'; END IF;
    UPDATE public.payout_requests
      SET status='approved', approved_at=now(), approved_by=v_uid
      WHERE id=v_p.id;

  ELSIF p_target_status = 'paid' AND v_p.status = 'approved' THEN
    IF v_role NOT IN ('manager','submanager','agency','webhost') THEN RAISE EXCEPTION 'Only an administrator can mark payouts paid' USING ERRCODE='42501'; END IF;
    IF NULLIF(trim(p_payment_reference),'') IS NULL THEN RAISE EXCEPTION 'Payment reference required'; END IF;
    IF p_management_fee_pct IS NOT NULL AND (p_management_fee_pct < 0 OR p_management_fee_pct > 100) THEN RAISE EXCEPTION 'Invalid management fee'; END IF;
    IF v_p.recipient_type = 'manager' AND v_p.manager_id IS NULL THEN RAISE EXCEPTION 'Managed payout has no manager destination'; END IF;

    -- Snapshot the currently configured landlord destination at the moment funds are marked paid.
    SELECT to_jsonb(lbd) INTO v_bank
    FROM public.landlord_bank_details lbd
    WHERE lbd.landlord_user_id = v_p.landlord_user_id
    LIMIT 1;

    v_net := round(v_p.amount * (1 - COALESCE(p_management_fee_pct,0) / 100), 2);
    UPDATE public.payout_requests
      SET status='paid', paid_at=now(),
          payment_method=NULLIF(trim(p_payment_method),''),
          payment_reference=NULLIF(trim(p_payment_reference),''),
          payment_proof_url=NULLIF(trim(p_payment_proof_url),''),
          management_fee_pct=p_management_fee_pct,
          management_fee_amt=CASE WHEN p_management_fee_pct IS NULL THEN NULL ELSE round(v_p.amount*p_management_fee_pct/100,2) END,
          net_amount=v_net,
          bank_details_snapshot=COALESCE(v_bank, bank_details_snapshot)
      WHERE id=v_p.id;

  ELSIF p_target_status = 'rejected' AND v_p.status = 'pending' THEN
    IF NULLIF(trim(p_rejection_reason),'') IS NULL THEN RAISE EXCEPTION 'Rejection reason required'; END IF;
    UPDATE public.payout_requests
      SET status='rejected', rejection_reason=NULLIF(trim(p_rejection_reason),''), approved_by=CASE WHEN v_role='landlord' THEN approved_by ELSE v_uid END
      WHERE id=v_p.id;

  ELSIF p_target_status = v_p.status THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'Invalid payout transition from % to %', v_p.status, p_target_status;
  END IF;

  SELECT * INTO v_p FROM public.payout_requests WHERE id=v_p.id;
  RETURN jsonb_build_object('id',v_p.id,'status',v_p.status,'paid_at',v_p.paid_at,'approved_at',v_p.approved_at,'net_amount',v_p.net_amount);
END $function$

;

CREATE OR REPLACE FUNCTION public.create_payout_request_atomic(p_property_id uuid, p_landlord_user_id uuid, p_amount numeric, p_period_start date, p_period_end date, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_role text; v_manager uuid; v_id uuid; v_share numeric; v_collected numeric; v_entitled numeric; v_dest text; v_fee numeric; v_ded numeric;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE='28000'; END IF;
  SELECT role INTO v_role FROM public.user_roles WHERE user_id=v_uid LIMIT 1;
  IF v_role = 'landlord' THEN
    IF p_landlord_user_id IS DISTINCT FROM v_uid THEN RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501'; END IF;
  ELSIF v_role IN ('manager','submanager','agency','webhost') THEN
    IF v_role='submanager' THEN SELECT manager_id INTO v_manager FROM public.manager_submanagers WHERE submanager_user_id=v_uid LIMIT 1; ELSE v_manager:=v_uid; END IF;
    IF v_role <> 'webhost' AND NOT EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=p_property_id AND pl.landlord_user_id=p_landlord_user_id AND pl.manager_id=COALESCE(v_manager,v_uid)) THEN
      RAISE EXCEPTION 'Property is not in caller portfolio' USING ERRCODE='42501';
    END IF;
  ELSE RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end < p_period_start THEN RAISE EXCEPTION 'Invalid payout request'; END IF;
  SELECT manager_id, COALESCE(revenue_share_pct,100) INTO v_manager, v_share FROM public.property_landlords WHERE property_id=p_property_id AND landlord_user_id=p_landlord_user_id LIMIT 1;

  IF EXISTS (SELECT 1 FROM public.payout_requests r
             WHERE r.property_id=p_property_id AND r.landlord_user_id=p_landlord_user_id
               AND r.status IN ('pending','approved','paid')
               AND r.period_start <= p_period_end AND r.period_end >= p_period_start) THEN
    RAISE EXCEPTION 'A payout request already exists for this property and period' USING ERRCODE='23505';
  END IF;

  IF v_role <> 'webhost' THEN
    -- Cap at what is actually owed: money the manager holds for this owner, after the management fee and deductions.
    SELECT pr->>'destination', COALESCE((pr->>'collected')::numeric,0), COALESCE((pr->>'fee')::numeric,0), COALESCE((pr->>'deductions')::numeric,0)
      INTO v_dest, v_collected, v_fee, v_ded
      FROM jsonb_array_elements(COALESCE(public._client_money_core(v_manager,NULL,p_period_start,p_period_end,p_landlord_user_id)->'clients','[]'::jsonb)) c,
           jsonb_array_elements(c->'properties') pr
     WHERE (pr->>'property_id')::uuid = p_property_id;
    IF v_dest IS DISTINCT FROM 'manager' THEN
      RAISE EXCEPTION 'This owner collects rent directly for this property, so there is nothing to pay out' USING ERRCODE='22003';
    END IF;
    v_entitled := GREATEST(round(v_collected - v_fee - v_ded, 2), 0);
    IF round(p_amount,2) > v_entitled THEN
      RAISE EXCEPTION 'Requested amount exceeds what is owed for the period after fees and deductions (available: %)', v_entitled USING ERRCODE='22003';
    END IF;
  END IF;

  INSERT INTO public.payout_requests(property_id,landlord_user_id,manager_id,recipient_type,amount,period_start,period_end,notes,status)
  VALUES(p_property_id,p_landlord_user_id,v_manager,CASE WHEN v_manager IS NULL THEN 'webhost' ELSE 'manager' END,round(p_amount,2),p_period_start,p_period_end,NULLIF(trim(p_notes),''),'pending')
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('id',v_id,'status','pending');
END;
$function$

;

-- Per-client money for an agency: what came in, the agency fee, deductions, what is owed and what is still held.
-- Whose books the caller may see: a manager sees their own; an unrestricted sub-manager who may view
-- invoices sees their manager's; everyone else (including property-restricted staff) sees nothing.
CREATE OR REPLACE FUNCTION public.finance_scope_manager_id() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN NULL
    WHEN EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id=auth.uid() AND ur.role IN ('manager','agency')) THEN auth.uid()
    ELSE (SELECT sp.manager_id FROM public.submanager_permissions sp
          WHERE sp.submanager_user_id=auth.uid() AND sp.can_view_invoices AND NOT COALESCE(sp.restrict_to_assigned_properties,false) LIMIT 1)
  END
$$;
REVOKE ALL ON FUNCTION public.finance_scope_manager_id() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.finance_scope_manager_id() TO authenticated,service_role;

CREATE OR REPLACE FUNCTION public._client_money_core(
  p_manager_id uuid, p_agency_id uuid, p_period_start date, p_period_end date, p_landlord_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_manager uuid; v_months int;
BEGIN
  IF p_period_end < p_period_start THEN RAISE EXCEPTION 'Invalid period'; END IF;
  v_manager := p_manager_id;
  v_months := ((extract(year FROM p_period_end)*12+extract(month FROM p_period_end))-(extract(year FROM p_period_start)*12+extract(month FROM p_period_start))+1)::int;

  RETURN jsonb_build_object(
    'agency_id',p_agency_id,'period_start',p_period_start,'period_end',p_period_end,
    'deductions_basis','Active recurring deductions on each building',
    'clients',COALESCE((
      SELECT jsonb_agg(c ORDER BY c->>'landlord_name') FROM (
        SELECT jsonb_build_object(
          'landlord_user_id',x.landlord_user_id,
          'landlord_name',COALESCE(NULLIF(pr.full_name,''),pr.email,'Landlord'),
          'collected_by_agency',round(SUM(x.share_agency),2),
          'collected_direct_by_landlord',round(SUM(x.share_direct),2),
          'agency_fee',round(SUM(x.fee),2),
          'deductions',round(SUM(x.ded),2),
          'payable_to_landlord',round(GREATEST(SUM(x.share_agency)-SUM(CASE WHEN x.dest='manager' THEN x.fee ELSE 0 END)-SUM(x.ded),0),2),
          'fee_due_from_landlord',round(SUM(CASE WHEN x.dest='landlord' THEN x.fee ELSE 0 END),2),
          'paid_out',round(COALESCE((SELECT SUM(po.amount) FROM public.payout_requests po WHERE po.manager_id=v_manager AND po.landlord_user_id=x.landlord_user_id AND po.status='paid' AND po.period_end>=p_period_start AND po.period_start<=p_period_end),0),2),
          'pending_payout',round(COALESCE((SELECT SUM(po.amount) FROM public.payout_requests po WHERE po.manager_id=v_manager AND po.landlord_user_id=x.landlord_user_id AND po.status IN ('pending','approved') AND po.period_end>=p_period_start AND po.period_start<=p_period_end),0),2),
          'properties',jsonb_agg(jsonb_build_object(
            'property_id',x.property_id,'property_name',x.property_name,'destination',x.dest,'share_pct',x.share_pct,
            'collected',round(x.share_agency+x.share_direct,2),'fee',round(x.fee,2),'deductions',round(x.ded,2)) ORDER BY x.property_name)
        ) c
        FROM (
          SELECT pl.landlord_user_id, pl.property_id, pr2.name property_name, pl.payment_destination dest, pl.revenue_share_pct share_pct,
            CASE WHEN pl.payment_destination='manager' THEN s.share ELSE 0 END share_agency,
            CASE WHEN pl.payment_destination='landlord' THEN s.share ELSE 0 END share_direct,
            CASE WHEN COALESCE(pl.agency_fee_value,0) > 0 THEN
              CASE COALESCE(pl.agency_fee_model,'none')
                WHEN 'percent_of_collections' THEN s.share*pl.agency_fee_value/100
                WHEN 'flat_monthly' THEN pl.agency_fee_value*v_months
                WHEN 'flat_per_invoice' THEN pl.agency_fee_value*s.n
                ELSE s.share*COALESCE(pl.management_fee_pct,0)/100 END
            ELSE s.share*COALESCE(pl.management_fee_pct,0)/100 END fee,
            COALESCE((SELECT SUM(CASE WHEN d.deduction_type='percentage' THEN s.share*d.amount/100 ELSE d.amount END)
                      FROM public.property_deductions d WHERE d.property_id=pl.property_id AND d.is_active AND d.is_recurring),0) ded
          FROM public.property_landlords pl
          JOIN public.properties pr2 ON pr2.id=pl.property_id
          CROSS JOIN LATERAL (
            SELECT COALESCE(SUM(p.amount),0)*pl.revenue_share_pct/100 share, count(*) n
            FROM public.payments p
            WHERE p.property_id=pl.property_id AND p.status='completed'
              AND COALESCE(p.completed_at,p.created_at)::date BETWEEN p_period_start AND p_period_end
          ) s
          WHERE pl.manager_id=v_manager AND (p_landlord_id IS NULL OR pl.landlord_user_id=p_landlord_id)
        ) x
        LEFT JOIN public.profiles pr ON pr.id=x.landlord_user_id
        GROUP BY x.landlord_user_id, pr.full_name, pr.email
      ) t
    ),'[]'::jsonb)
  );
END $$;

-- Arrears by age, plus the biggest debtors.
CREATE OR REPLACE FUNCTION public.get_agency_client_money(
  p_agency_id uuid, p_period_start date, p_period_end date, p_landlord_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_manager uuid;
BEGIN
  IF NOT (public.can_manage_agency_admin(p_agency_id,'view_financials') OR public.can_manage_agency_admin(p_agency_id,'close_books')) THEN
    RAISE EXCEPTION 'Agency financial access denied' USING ERRCODE='42501';
  END IF;
  SELECT manager_id INTO v_manager FROM public.agencies WHERE id=p_agency_id;
  RETURN public._client_money_core(v_manager,p_agency_id,p_period_start,p_period_end,p_landlord_id);
END $$;

-- Same money view for a stand-alone property manager (no agency): scoped to the caller's own portfolio.
CREATE OR REPLACE FUNCTION public.get_manager_client_money(
  p_period_start date, p_period_end date, p_landlord_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
BEGIN
  IF public.finance_scope_manager_id() IS NULL THEN
    RAISE EXCEPTION 'Manager financial access denied' USING ERRCODE='42501';
  END IF;
  RETURN public._client_money_core(public.finance_scope_manager_id(),NULL,p_period_start,p_period_end,p_landlord_id);
END $$;

CREATE OR REPLACE FUNCTION public._arrears_ageing_core(v_manager uuid, p_only_landlord_linked boolean)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
BEGIN
  RETURN (
    WITH open_inv AS (
      SELECT i.id,i.tenant_id,i.property_id,i.balance_due,
             GREATEST(current_date-i.due_date,0) days_late
      FROM public.invoices i
      WHERE i.manager_id=v_manager AND i.balance_due>0
        AND (NOT p_only_landlord_linked OR EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=i.property_id AND pl.manager_id=v_manager))
        AND i.status NOT IN ('paid','cancelled','forgiven','refunded','failed')
            )
    SELECT jsonb_build_object(
      'current',round(COALESCE(SUM(balance_due) FILTER (WHERE days_late=0),0),2),
      'd1_30',round(COALESCE(SUM(balance_due) FILTER (WHERE days_late BETWEEN 1 AND 30),0),2),
      'd31_60',round(COALESCE(SUM(balance_due) FILTER (WHERE days_late BETWEEN 31 AND 60),0),2),
      'd61_90',round(COALESCE(SUM(balance_due) FILTER (WHERE days_late BETWEEN 61 AND 90),0),2),
      'd90_plus',round(COALESCE(SUM(balance_due) FILTER (WHERE days_late>90),0),2),
      'open_invoices',count(*),
      'top_debtors',COALESCE((
        SELECT jsonb_agg(d ORDER BY (d->>'overdue')::numeric DESC) FROM (
          SELECT jsonb_build_object('tenant_id',o.tenant_id,'tenant_name',t.name,'unit',t.unit,'property_id',o.property_id,'property_name',pr.name,
                 'overdue',round(SUM(o.balance_due),2),'oldest_days',max(o.days_late)) d
          FROM open_inv o LEFT JOIN public.tenants t ON t.id=o.tenant_id LEFT JOIN public.properties pr ON pr.id=o.property_id
          WHERE o.days_late>0 GROUP BY o.tenant_id,t.name,t.unit,o.property_id,pr.name
          ORDER BY SUM(o.balance_due) DESC LIMIT 8
        ) z),'[]'::jsonb)
    ) FROM open_inv
  );
END $$;

CREATE OR REPLACE FUNCTION public.get_agency_arrears_ageing(p_agency_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_manager uuid;
BEGIN
  IF NOT (public.can_manage_agency_admin(p_agency_id,'view_financials') OR public.can_manage_agency_admin(p_agency_id,'close_books')) THEN
    RAISE EXCEPTION 'Agency financial access denied' USING ERRCODE='42501';
  END IF;
  SELECT manager_id INTO v_manager FROM public.agencies WHERE id=p_agency_id;
  RETURN public._arrears_ageing_core(v_manager,true);
END $$;

CREATE OR REPLACE FUNCTION public.get_manager_arrears_ageing()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
BEGIN
  IF public.finance_scope_manager_id() IS NULL THEN
    RAISE EXCEPTION 'Manager financial access denied' USING ERRCODE='42501';
  END IF;
  RETURN public._arrears_ageing_core(public.finance_scope_manager_id(),false);
END $$;

CREATE OR REPLACE FUNCTION public._approvals_core(v_manager uuid, p_agency_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
BEGIN
  RETURN jsonb_build_object(
    'evidence',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',e.id,'amount',e.reported_amount,'payer',e.payer_name,'payment_date',e.payment_date,'status',e.status,'property_id',e.property_id) ORDER BY e.created_at)
      FROM (SELECT * FROM public.agency_payment_evidence WHERE agency_id=p_agency_id AND status IN ('pending','needs_review') ORDER BY created_at LIMIT 25) e),'[]'::jsonb),
    'payouts',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',po.id,'amount',po.amount,'status',po.status,'property_id',po.property_id,'landlord_user_id',po.landlord_user_id,'period_start',po.period_start,'period_end',po.period_end) ORDER BY po.created_at)
      FROM (SELECT * FROM public.payout_requests WHERE manager_id=v_manager AND status IN ('pending','approved') ORDER BY created_at LIMIT 25) po),'[]'::jsonb),
    'notices',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',n.id,'tenant',n.tenant_name,'unit',n.unit_number,'property',n.property_name,'move_out',n.intended_move_out_date) ORDER BY n.created_at)
      FROM (SELECT * FROM public.vacation_notices WHERE manager_id=v_manager AND acknowledged_at IS NULL ORDER BY created_at LIMIT 25) n),'[]'::jsonb)
  );
END $$;


-- One queue for everything waiting on a decision.
CREATE OR REPLACE FUNCTION public.get_agency_approvals_queue(p_agency_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_manager uuid;
BEGIN
  IF public.agency_id_for_user(auth.uid()) IS DISTINCT FROM p_agency_id AND NOT public.can_manage_agency_admin(p_agency_id,'view_financials') THEN
    RAISE EXCEPTION 'Agency access denied' USING ERRCODE='42501';
  END IF;
  SELECT manager_id INTO v_manager FROM public.agencies WHERE id=p_agency_id;
  RETURN public._approvals_core(v_manager,p_agency_id);
END $$;

CREATE OR REPLACE FUNCTION public.get_manager_approvals_queue()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
BEGIN
  IF public.finance_scope_manager_id() IS NULL THEN
    RAISE EXCEPTION 'Manager access denied' USING ERRCODE='42501';
  END IF;
  RETURN public._approvals_core(public.finance_scope_manager_id(),NULL);
END $$;

REVOKE ALL ON FUNCTION public._client_money_core(uuid,uuid,date,date,uuid), public._arrears_ageing_core(uuid,boolean), public._approvals_core(uuid,uuid), public.get_manager_approvals_queue(), public.get_manager_arrears_ageing(), public.get_manager_client_money(date,date,uuid), public.get_agency_client_money(uuid,date,date,uuid), public.get_agency_arrears_ageing(uuid), public.get_agency_approvals_queue(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_manager_approvals_queue(), public.get_manager_arrears_ageing(), public.get_manager_client_money(date,date,uuid), public.get_agency_client_money(uuid,date,date,uuid), public.get_agency_arrears_ageing(uuid), public.get_agency_approvals_queue(uuid) TO authenticated,service_role;

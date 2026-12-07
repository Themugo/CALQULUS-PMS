-- 068: payout role resolution and platform-staff authority.
-- create/transition_payout_request_atomic picked the caller's role with `SELECT role ... LIMIT 1` and no ORDER BY, so a
-- user holding several roles (every signup also gets a pending manager role) resolved to an arbitrary one: landlords
-- could be refused their own request, and a pending/suspended manager still counted as a manager. The role is now
-- chosen deterministically (landlord when acting on their own request, otherwise webhost > approved manager >
-- submanager > agency; unapproved managers are ignored). Platform staff additionally need super_admin or the billing /
-- system-landlord permission, and may only create payouts for platform-managed (no manager) properties.
CREATE OR REPLACE FUNCTION public.create_payout_request_atomic(p_property_id uuid, p_landlord_user_id uuid, p_amount numeric, p_period_start date, p_period_end date, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_role text; v_manager uuid; v_id uuid; v_share numeric; v_collected numeric; v_entitled numeric; v_dest text; v_fee numeric; v_ded numeric;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE='28000'; END IF;
  IF p_landlord_user_id IS NOT DISTINCT FROM v_uid AND EXISTS (SELECT 1 FROM public.user_roles WHERE user_id=v_uid AND role::text='landlord') THEN
    v_role := 'landlord';
  ELSE
    SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id=v_uid AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 ELSE 9 END LIMIT 1;
  END IF;
  IF v_role = 'webhost' AND NOT EXISTS (SELECT 1 FROM public.admin_permissions ap WHERE ap.user_id = v_uid AND (ap.admin_level = 'super_admin' OR ap.can_manage_billing OR ap.can_manage_system_landlords)) THEN RAISE EXCEPTION 'Platform billing permission required' USING ERRCODE='42501'; END IF;
  IF v_role = 'landlord' THEN
    IF p_landlord_user_id IS DISTINCT FROM v_uid THEN RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501'; END IF;
  ELSIF v_role IN ('manager','submanager','agency','webhost') THEN
    IF v_role='submanager' THEN SELECT manager_id INTO v_manager FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'MANAGER_ONLY') LIMIT 1; ELSE v_manager:=v_uid; END IF;
    IF v_role <> 'webhost' AND NOT EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=p_property_id AND pl.landlord_user_id=p_landlord_user_id AND pl.manager_id=COALESCE(v_manager,v_uid)) THEN
      RAISE EXCEPTION 'Property is not in caller portfolio' USING ERRCODE='42501';
    END IF;
  ELSE RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end < p_period_start THEN RAISE EXCEPTION 'Invalid payout request'; END IF;
  SELECT manager_id, COALESCE(revenue_share_pct,100) INTO v_manager, v_share FROM public.property_landlords WHERE property_id=p_property_id AND landlord_user_id=p_landlord_user_id LIMIT 1;

  IF v_role = 'webhost' AND v_manager IS NOT NULL THEN RAISE EXCEPTION 'Platform staff may only create payouts for platform-managed properties' USING ERRCODE='42501'; END IF;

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
$function$;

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

  IF v_p.landlord_user_id = v_uid AND EXISTS (SELECT 1 FROM public.user_roles WHERE user_id=v_uid AND role::text='landlord') THEN
    v_role := 'landlord';
  ELSE
    SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id = v_uid AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 ELSE 9 END LIMIT 1;
  END IF;
  IF v_role = 'webhost' AND NOT EXISTS (SELECT 1 FROM public.admin_permissions ap WHERE ap.user_id = v_uid AND (ap.admin_level = 'super_admin' OR ap.can_manage_billing OR ap.can_manage_system_landlords)) THEN RAISE EXCEPTION 'Platform billing permission required' USING ERRCODE='42501'; END IF;
  IF v_role = 'submanager' THEN
    SELECT manager_id INTO v_manager FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'MANAGER_ONLY') LIMIT 1;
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
END $function$;

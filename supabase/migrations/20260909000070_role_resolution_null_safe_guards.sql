-- 070: SECURITY: functions that resolved the caller's role with `SELECT role INTO v_role ... LIMIT 1` (no ORDER BY) and then
-- guarded with `v_role <> 'webhost' AND NOT EXISTS (...)`. A caller with NO role row (trivially created by signing up with
-- role metadata 'none') got v_role = NULL, the guard evaluated to NULL and did not raise, so such an account could e.g. raise a
-- fraud flag on any payment id or move any notification failure. Role is now picked deterministically (unapproved managers
-- ignored) and a missing role is refused.

CREATE OR REPLACE FUNCTION public.claim_notification_failure_retry_atomic(p_id uuid)
 RETURNS notification_failures
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.notification_failures%ROWTYPE;
  v_role text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_row FROM public.notification_failures WHERE id=p_id FOR UPDATE;
  IF v_row.id IS NULL THEN RAISE EXCEPTION 'Notification failure not found' USING ERRCODE='P0002'; END IF;
  SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id = v_uid
    AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 WHEN 'tenant' THEN 5 WHEN 'landlord' THEN 6 ELSE 9 END LIMIT 1;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Authorization required' USING ERRCODE = '42501'; END IF;
  IF v_role <> 'webhost' AND v_uid IS DISTINCT FROM v_row.manager_id AND NOT public.submanager_allows(v_row.manager_id, v_uid, 'can_manage_maintenance') THEN
    RAISE EXCEPTION 'Notification failure authorization required' USING ERRCODE='42501';
  END IF;
  IF v_row.status <> 'pending' THEN RAISE EXCEPTION 'Only pending failures can be retried' USING ERRCODE='22023'; END IF;
  IF v_row.attempts >= 3 THEN RAISE EXCEPTION 'Retry limit reached; resolve the failure manually' USING ERRCODE='42901'; END IF;
  IF v_row.last_retry_at IS NOT NULL AND v_row.last_retry_at > now()-interval '60 seconds' THEN
    RAISE EXCEPTION 'Please wait before retrying this notification' USING ERRCODE='42901';
  END IF;

  UPDATE public.notification_failures
  SET attempts=attempts+1, last_retry_at=now()
  WHERE id=p_id
  RETURNING * INTO v_row;
  RETURN v_row;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_dispute_atomic(p_tenant_id uuid, p_invoice_id uuid, p_reason text, p_evidence_urls text[] DEFAULT '{}'::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_manager uuid;
  v_tenant public.tenants%ROWTYPE;
  v_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE='28000'; END IF;
  IF p_reason IS NULL OR trim(p_reason)='' THEN RAISE EXCEPTION 'Reason is required'; END IF;

  SELECT * INTO v_tenant FROM public.tenants WHERE id=p_tenant_id FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tenant not found'; END IF;

  SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id = v_uid
    AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 WHEN 'tenant' THEN 5 WHEN 'landlord' THEN 6 ELSE 9 END LIMIT 1;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Authorization required' USING ERRCODE = '42501'; END IF;
  IF v_role='tenant' THEN
    IF NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id=v_uid AND ur.tenant_id=v_tenant.id) AND lower(COALESCE(v_tenant.email,'')) <> lower(COALESCE((SELECT email FROM auth.users WHERE id=v_uid),'')) THEN
      RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501';
    END IF;
  ELSIF v_role IN ('manager','submanager') THEN
    IF v_role='submanager' THEN SELECT manager_id INTO v_manager FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'can_record_payments') LIMIT 1; ELSE v_manager:=v_uid; END IF;
    IF v_tenant.manager_id IS DISTINCT FROM v_manager THEN RAISE EXCEPTION 'Tenant is outside caller portfolio' USING ERRCODE='42501'; END IF;
  ELSE
    RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501';
  END IF;

  IF p_invoice_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.invoices WHERE id=p_invoice_id AND tenant_id=p_tenant_id) THEN
    RAISE EXCEPTION 'Invoice does not belong to tenant';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.disputes d
    WHERE d.tenant_id=p_tenant_id
      AND (p_invoice_id IS NULL OR d.invoice_id=p_invoice_id)
      AND d.status IN ('open','under_review')
  ) THEN
    RAISE EXCEPTION 'An open dispute already exists for this case';
  END IF;

  INSERT INTO public.disputes(tenant_id,invoice_id,reason,status,evidence_urls)
  VALUES(p_tenant_id,p_invoice_id,trim(p_reason),'open',COALESCE(p_evidence_urls,'{}'))
  RETURNING id INTO v_id;
  RETURN jsonb_build_object('id',v_id,'status','open');
END $function$;

CREATE OR REPLACE FUNCTION public.create_fraud_flag_atomic(p_payment_id uuid, p_reason text, p_risk_score integer)
 RETURNS fraud_flags
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_role text; v_payment public.payment_transactions%ROWTYPE; v_row public.fraud_flags%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF trim(coalesce(p_reason,''))='' THEN RAISE EXCEPTION 'Fraud reason is required' USING ERRCODE='22023'; END IF;
  IF p_risk_score < 0 OR p_risk_score > 100 THEN RAISE EXCEPTION 'Risk score must be between 0 and 100' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_payment FROM public.payment_transactions WHERE id=p_payment_id FOR UPDATE;
  IF v_payment.id IS NULL THEN RAISE EXCEPTION 'Payment transaction not found' USING ERRCODE='P0002'; END IF;
  SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id = v_uid
    AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 WHEN 'tenant' THEN 5 WHEN 'landlord' THEN 6 ELSE 9 END LIMIT 1;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Authorization required' USING ERRCODE = '42501'; END IF;
  IF v_role<>'webhost' AND NOT EXISTS (
    SELECT 1 FROM public.properties p WHERE p.manager_id=v_uid AND p.id IN (SELECT i.property_id FROM public.invoices i WHERE i.id=v_payment.invoice_id)
  ) AND NOT EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=v_payment.invoice_id AND i.manager_id=v_uid) THEN
    RAISE EXCEPTION 'Fraud flag portfolio authorization required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_row FROM public.fraud_flags WHERE payment_id=p_payment_id AND resolved_at IS NULL LIMIT 1 FOR UPDATE;
  IF v_row.id IS NOT NULL THEN
    UPDATE public.fraud_flags SET flag_reason=p_reason, risk_score=p_risk_score, flag_severity=CASE WHEN p_risk_score>=80 THEN 'critical' WHEN p_risk_score>=60 THEN 'high' WHEN p_risk_score>=40 THEN 'medium' ELSE 'low' END WHERE id=v_row.id RETURNING * INTO v_row;
    RETURN v_row;
  END IF;
  INSERT INTO public.fraud_flags(invoice_id,tenant_id,payment_id,flag_reason,risk_score,flag_severity) VALUES(v_payment.invoice_id,v_payment.tenant_id,p_payment_id,p_reason,p_risk_score,CASE WHEN p_risk_score>=80 THEN 'critical' WHEN p_risk_score>=60 THEN 'high' WHEN p_risk_score>=40 THEN 'medium' ELSE 'low' END) RETURNING * INTO v_row;
  RETURN v_row;
END;
$function$;

CREATE OR REPLACE FUNCTION public.resolve_dispute_atomic(p_dispute_id uuid, p_resolution_note text, p_status text DEFAULT 'resolved'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid:=auth.uid(); v_role text; v_manager uuid; v_d public.disputes%ROWTYPE; v_tenant public.tenants%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE='28000'; END IF;
  SELECT * INTO v_d FROM public.disputes WHERE id=p_dispute_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Dispute not found'; END IF;
  IF v_d.status NOT IN ('open','under_review') THEN RAISE EXCEPTION 'Dispute is already closed'; END IF;
  IF p_status NOT IN ('resolved','dismissed') THEN RAISE EXCEPTION 'Invalid dispute status'; END IF;
  IF NULLIF(trim(p_resolution_note),'') IS NULL THEN RAISE EXCEPTION 'Resolution note required'; END IF;

  SELECT * INTO v_tenant FROM public.tenants WHERE id=v_d.tenant_id;
  SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id = v_uid
    AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 WHEN 'tenant' THEN 5 WHEN 'landlord' THEN 6 ELSE 9 END LIMIT 1;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Authorization required' USING ERRCODE = '42501'; END IF;
  IF v_role='submanager' THEN SELECT manager_id INTO v_manager FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'can_record_payments') LIMIT 1; ELSE v_manager:=v_uid; END IF;
  IF v_role NOT IN ('manager','submanager','webhost') OR (v_role<>'webhost' AND v_tenant.manager_id IS DISTINCT FROM v_manager) THEN
    RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.disputes
    SET status=p_status,resolution_note=NULLIF(trim(p_resolution_note),''),resolved_by=v_uid,resolved_at=now()
    WHERE id=v_d.id;
  RETURN jsonb_build_object('id',v_d.id,'status',p_status);
END $function$;

CREATE OR REPLACE FUNCTION public.transition_notification_failure_atomic(p_id uuid, p_status text)
 RETURNS notification_failures
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_row public.notification_failures%ROWTYPE;
  v_manager uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_status NOT IN ('pending','replayed','resolved','ignored') THEN RAISE EXCEPTION 'Invalid notification failure status' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_row FROM public.notification_failures WHERE id=p_id FOR UPDATE;
  IF v_row.id IS NULL THEN RAISE EXCEPTION 'Notification failure not found' USING ERRCODE='P0002'; END IF;
  v_manager := v_row.manager_id;
  SELECT ur.role::text INTO v_role FROM public.user_roles ur WHERE ur.user_id = v_uid
    AND (ur.role::text <> 'manager' OR COALESCE(ur.approval_status,'approved') = 'approved') ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 WHEN 'agency' THEN 4 WHEN 'tenant' THEN 5 WHEN 'landlord' THEN 6 ELSE 9 END LIMIT 1;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Authorization required' USING ERRCODE = '42501'; END IF;
  IF v_role <> 'webhost' AND v_uid IS DISTINCT FROM v_manager AND NOT public.submanager_allows(v_manager, v_uid, 'can_manage_maintenance') THEN
    RAISE EXCEPTION 'Notification failure authorization required' USING ERRCODE='42501';
  END IF;

  UPDATE public.notification_failures
  SET status=p_status,
      resolved_at=CASE WHEN p_status IN ('resolved','ignored') THEN COALESCE(resolved_at,now()) ELSE NULL END,
      resolved_by=CASE WHEN p_status IN ('resolved','ignored') THEN v_uid ELSE NULL END,
      attempts=CASE WHEN p_status='replayed' THEN attempts+1 ELSE attempts END,
      last_retry_at=CASE WHEN p_status='replayed' THEN now() ELSE last_retry_at END
  WHERE id=p_id
  RETURNING * INTO v_row;
  RETURN v_row;
END;
$function$;

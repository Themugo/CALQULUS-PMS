-- 048: permission-aware sub-manager checks for SECURITY DEFINER RPCs.
-- Before: ~89 functions treated ANY membership row as the manager. After: the
-- membership must also carry the permission matching the function's purpose,
-- and be unrestricted (property is not provable here). Manager-only
-- functions (payouts, assurance, landlord linking, property billing config,
-- tenancy transfer) no longer accept sub-managers. Restricted sub-managers
-- lose these RPCs until a property-aware check is added (documented).
CREATE OR REPLACE FUNCTION public.submanager_allows(p_manager_id uuid, p_sub uuid, p_perm text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $f$
  SELECT p_sub IS NOT NULL AND p_manager_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.manager_submanagers ms
    JOIN public.submanager_permissions sp
      ON sp.submanager_user_id = ms.submanager_user_id AND sp.manager_id = ms.manager_id
    WHERE ms.manager_id = p_manager_id AND ms.submanager_user_id = p_sub
      AND COALESCE(sp.restrict_to_assigned_properties, false) = false
      AND CASE p_perm
        WHEN 'can_view_properties' THEN sp.can_view_properties
        WHEN 'can_view_tenants' THEN sp.can_view_tenants
        WHEN 'can_view_leases' THEN sp.can_view_leases
        WHEN 'can_view_invoices' THEN sp.can_view_invoices
        WHEN 'can_view_maintenance' THEN sp.can_view_maintenance
        WHEN 'can_view_activity_logs' THEN sp.can_view_activity_logs
        WHEN 'can_record_payments' THEN sp.can_record_payments
        WHEN 'can_edit_tenants' THEN sp.can_edit_tenants
        WHEN 'can_manage_maintenance' THEN sp.can_manage_maintenance
        WHEN 'can_create_invoices' THEN sp.can_create_invoices
        WHEN 'can_send_notices' THEN sp.can_send_notices
        ELSE false END);
$f$;
REVOKE ALL ON FUNCTION public.submanager_allows(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submanager_allows(uuid,uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.advance_collection_recovery_stage_atomic(p_case_id uuid, p_stage text, p_next_action_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_case public.collection_recovery_cases%ROWTYPE; v_ok boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_stage NOT IN ('reminder','follow_up','escalated','promise_to_pay','final_notice','resolved','closed') THEN RAISE EXCEPTION 'Invalid recovery stage' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_case FROM public.collection_recovery_cases WHERE id=p_case_id FOR UPDATE;
  IF v_case.id IS NULL THEN RAISE EXCEPTION 'Recovery case not found' USING ERRCODE='P0002'; END IF;
  SELECT v_case.manager_id=v_uid OR public.submanager_allows(v_case.manager_id, v_uid, 'can_record_payments') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Recovery case scope unauthorized' USING ERRCODE='42501'; END IF;
  UPDATE public.collection_recovery_cases SET stage=p_stage,next_action_at=coalesce(p_next_action_at,next_action_at),notes=coalesce(p_notes,notes),last_contacted_at=CASE WHEN p_stage IN ('reminder','follow_up','escalated','final_notice') THEN now() ELSE last_contacted_at END,resolved_at=CASE WHEN p_stage IN ('resolved','closed') THEN now() ELSE NULL END,updated_at=now() WHERE id=p_case_id;
  RETURN jsonb_build_object('id',p_case_id,'stage',p_stage);
END $function$;

CREATE OR REPLACE FUNCTION public.apply_tenant_credit_atomic(p_tenant_id uuid, p_manager_id uuid DEFAULT NULL::uuid, p_recorded_by uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_credit numeric := 0;
  v_remaining numeric := 0;
  v_applied numeric := 0;
  v_cleared integer := 0;
  v_manager_id uuid;
  v_ledger record;
  v_invoice record;
  v_to_apply numeric;
  v_new_balance numeric;
BEGIN
  SELECT manager_id INTO v_manager_id FROM public.tenants WHERE id = p_tenant_id FOR UPDATE;
  IF v_manager_id IS NULL THEN
    RAISE EXCEPTION 'Tenant not found' USING ERRCODE = 'P0002';
  END IF;
  IF p_manager_id IS NOT NULL AND p_manager_id <> v_manager_id THEN
    RAISE EXCEPTION 'Tenant is outside the requested manager portfolio' USING ERRCODE = '42501';
  END IF;

  IF auth.role() <> 'service_role' THEN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000'; END IF;
    IF NOT (
      auth.uid() = v_manager_id OR public.submanager_allows(v_manager_id, auth.uid(), 'can_record_payments')
    ) THEN
      RAISE EXCEPTION 'Unauthorized credit application' USING ERRCODE = '42501';
    END IF;
    IF p_recorded_by IS NULL THEN p_recorded_by := auth.uid(); END IF;
  END IF;

  -- Lock the latest ledger row to serialize competing credit applications.
  SELECT id, balance_after, manager_id INTO v_ledger
  FROM public.tenant_credit_ledger
  WHERE tenant_id = p_tenant_id
  ORDER BY created_at DESC, id DESC
  LIMIT 1
  FOR UPDATE;
  v_credit := round(coalesce(v_ledger.balance_after, 0), 2);
  IF v_credit <= 0 THEN
    RETURN jsonb_build_object('applied', 0, 'invoices_cleared', 0, 'remaining_credit', 0);
  END IF;
  v_remaining := v_credit;

  FOR v_invoice IN
    SELECT id, invoice_number, balance_due, paid_amount
    FROM public.invoices
    WHERE tenant_id = p_tenant_id AND manager_id = v_manager_id
      AND status IN ('pending', 'overdue', 'partially_paid')
      AND round(coalesce(balance_due, amount), 2) > 0
    ORDER BY due_date ASC, id ASC
    FOR UPDATE
  LOOP
    EXIT WHEN v_remaining <= 0;
    v_to_apply := least(v_remaining, greatest(round(coalesce(v_invoice.balance_due, 0), 2), 0));
    IF v_to_apply <= 0 THEN CONTINUE; END IF;
    v_new_balance := greatest(round(coalesce(v_invoice.balance_due, 0) - v_to_apply, 2), 0);

    UPDATE public.invoices SET
      paid_amount = round(coalesce(paid_amount, 0) + v_to_apply, 2),
      balance_due = v_new_balance,
      status = CASE WHEN v_new_balance <= 0 THEN 'paid' ELSE 'partially_paid' END,
      paid_date = CASE WHEN v_new_balance <= 0 THEN current_date ELSE paid_date END,
      credit_applied = round(coalesce(credit_applied, 0) + v_to_apply, 2),
      updated_at = now()
    WHERE id = v_invoice.id;

    INSERT INTO public.payment_allocations (
      transaction_id, invoice_id, tenant_id, manager_id, allocated_amount, closes_invoice
    ) VALUES (
      NULL, v_invoice.id, p_tenant_id, v_manager_id, v_to_apply, v_new_balance <= 0
    );

    v_remaining := round(v_remaining - v_to_apply, 2);
    v_applied := round(v_applied + v_to_apply, 2);
    IF v_new_balance <= 0 THEN v_cleared := v_cleared + 1; END IF;

    INSERT INTO public.tenant_credit_ledger (
      tenant_id, manager_id, invoice_id, entry_type, amount, balance_after, description
    ) VALUES (
      p_tenant_id, v_manager_id, v_invoice.id, 'debit', v_to_apply, v_remaining,
      'Credit applied to invoice ' || coalesce(v_invoice.invoice_number, v_invoice.id::text)
    );
  END LOOP;

  RETURN jsonb_build_object(
    'applied', v_applied,
    'invoices_cleared', v_cleared,
    'remaining_credit', v_remaining
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.assign_operation_work_item_atomic(p_item_id uuid, p_assignee_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_item public.operation_work_items%ROWTYPE; v_ok boolean; v_assignee_ok boolean;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_item FROM public.operation_work_items WHERE id=p_item_id FOR UPDATE;
 IF v_item.id IS NULL THEN RAISE EXCEPTION 'Work item not found' USING ERRCODE='P0002'; END IF;
 SELECT v_item.manager_id=v_uid OR public.submanager_allows(v_item.manager_id, v_uid, 'can_manage_maintenance') INTO v_ok;
 IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Work item scope unauthorized' USING ERRCODE='42501'; END IF;
 SELECT p_assignee_id=v_item.manager_id OR public.submanager_allows(v_item.manager_id, p_assignee_id, 'can_manage_maintenance') INTO v_assignee_ok;
 IF NOT COALESCE(v_assignee_ok,false) THEN RAISE EXCEPTION 'Assignee is outside manager team' USING ERRCODE='42501'; END IF;
 UPDATE public.operation_work_items SET assigned_to=p_assignee_id,assigned_at=COALESCE(assigned_at,now()),updated_at=now() WHERE id=v_item.id;
 RETURN jsonb_build_object('id',v_item.id,'assigned_to',p_assignee_id);
END $function$;

CREATE OR REPLACE FUNCTION public.assign_payer_account_atomic(p_payer_party_id uuid, p_email text)
 RETURNS payment_parties
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.payment_parties%ROWTYPE; v_user uuid; v_manager uuid;
BEGIN
  SELECT * INTO v FROM public.payment_parties WHERE id=p_payer_party_id;
  IF v.id IS NULL THEN RAISE EXCEPTION 'Payer not found' USING ERRCODE='P0002'; END IF;
  v_manager:=v.manager_id;
  IF auth.uid()<>v_manager AND NOT public.submanager_allows(v_manager, auth.uid(), 'can_record_payments') THEN
    RAISE EXCEPTION 'Payer account assignment unauthorized' USING ERRCODE='42501';
  END IF;
  SELECT id INTO v_user FROM auth.users WHERE lower(email)=lower(trim(p_email)) LIMIT 1;
  IF v_user IS NULL THEN RAISE EXCEPTION 'No registered account matches that email' USING ERRCODE='P0002'; END IF;
  UPDATE public.payment_parties SET user_id=v_user,email=trim(p_email),updated_at=now() WHERE id=v.id RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.audit_payment_allocation_integrity(p_manager_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(transaction_id uuid, transaction_amount numeric, allocated_amount numeric, difference numeric, status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.role() = 'service_role' THEN NULL;
  ELSIF p_manager_id IS NULL OR NOT (p_manager_id=auth.uid() OR public.submanager_allows(p_manager_id, auth.uid(), 'can_view_invoices')) THEN
    RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT pt.id,
         round(pt.amount,2),
         round(COALESCE(SUM(pa.allocated_amount),0),2),
         round(pt.amount-COALESCE(SUM(pa.allocated_amount),0),2),
         CASE WHEN abs(pt.amount-COALESCE(SUM(pa.allocated_amount),0)) <= 0.01 THEN 'ok' ELSE 'mismatch' END
  FROM public.payment_transactions pt
  LEFT JOIN public.payment_allocations pa ON pa.transaction_id=pt.id
  WHERE pt.status='completed'
    AND (p_manager_id IS NULL OR pt.manager_id=p_manager_id)
  GROUP BY pt.id
  HAVING abs(pt.amount-COALESCE(SUM(pa.allocated_amount),0)) > 0.01
  ORDER BY pt.completed_at DESC NULLS LAST;
END $function$;

CREATE OR REPLACE FUNCTION public.auto_assign_operation_work_item_atomic(p_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_item public.operation_work_items%ROWTYPE; v_assignee uuid;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_item FROM public.operation_work_items WHERE id=p_item_id FOR UPDATE;
 IF v_item.id IS NULL THEN RAISE EXCEPTION 'Work item not found' USING ERRCODE='P0002'; END IF;
 IF NOT (v_item.manager_id=v_uid OR public.submanager_allows(v_item.manager_id, v_uid, 'can_manage_maintenance')) THEN RAISE EXCEPTION 'Work item scope unauthorized' USING ERRCODE='42501'; END IF;
 IF v_item.assigned_to IS NOT NULL THEN RETURN jsonb_build_object('id',v_item.id,'assigned_to',v_item.assigned_to,'changed',false); END IF;
 SELECT z.id INTO v_assignee FROM (
   SELECT v_item.manager_id id, count(w.id) FILTER(WHERE w.status IN('open','in_progress')) active_count FROM public.operation_work_items w WHERE w.manager_id=v_item.manager_id GROUP BY 1
   UNION ALL
   SELECT ms.submanager_user_id id, count(w.id) FILTER(WHERE w.status IN('open','in_progress')) active_count FROM public.manager_submanagers ms LEFT JOIN public.operation_work_items w ON w.manager_id=ms.manager_id AND w.assigned_to=ms.submanager_user_id WHERE ms.manager_id=v_item.manager_id GROUP BY 1
 ) z ORDER BY z.active_count ASC,z.id LIMIT 1;
 IF v_assignee IS NULL THEN RAISE EXCEPTION 'No eligible team member found' USING ERRCODE='P0002'; END IF;
 UPDATE public.operation_work_items SET assigned_to=v_assignee,assigned_at=now(),updated_at=now() WHERE id=v_item.id;
 RETURN jsonb_build_object('id',v_item.id,'assigned_to',v_assignee,'changed',true);
END $function$;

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
  SELECT role INTO v_role FROM public.user_roles WHERE user_id=v_uid LIMIT 1;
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

CREATE OR REPLACE FUNCTION public.complete_payment_recovery_atomic(p_transaction_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v public.payment_transactions%ROWTYPE; v_manager uuid; v_receipt public.issued_payment_receipts%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT * INTO v FROM public.payment_transactions WHERE id=p_transaction_id FOR UPDATE;
  IF v.id IS NULL THEN RAISE EXCEPTION 'Payment transaction not found' USING ERRCODE='P0002'; END IF;
  v_manager:=v.manager_id;
  IF v_uid<>v_manager AND NOT public.submanager_allows(v_manager, v_uid, 'can_record_payments') THEN
    RAISE EXCEPTION 'Payment recovery scope unauthorized' USING ERRCODE='42501';
  END IF;
  IF v.status <> 'completed' THEN RAISE EXCEPTION 'Only completed payments can be recovered' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_receipt FROM public.issued_payment_receipts WHERE transaction_id=v.id LIMIT 1;
  IF v_receipt.id IS NULL THEN
    SELECT * INTO v_receipt FROM public.issue_payment_receipt_atomic(v.id);
  END IF;
  PERFORM public.notify_payment_receipt_recipients_atomic(v_receipt.id);
  RETURN jsonb_build_object('transaction_id',v.id,'receipt_id',v_receipt.id,'receipt_number',v_receipt.receipt_number,'recovered',true);
END $function$;

CREATE OR REPLACE FUNCTION public.create_lease_renewal_case_atomic(p_lease_id uuid, p_proposed_rent numeric, p_proposed_end_date date, p_follow_up_at timestamp with time zone, p_manager_notes text)
 RETURNS lease_renewal_cases
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v public.lease_renewal_cases%ROWTYPE; l public.leases%ROWTYPE; t public.tenants%ROWTYPE; n public.tenant_notices%ROWTYPE; uid uuid:=auth.uid();
BEGIN
  IF uid IS NULL OR auth.role() <> 'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT * INTO l FROM public.leases WHERE id=p_lease_id AND status IN ('active','expiring') FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Active lease not found' USING ERRCODE='P0002'; END IF;
  IF NOT (l.manager_id=uid OR public.submanager_allows(l.manager_id, uid, 'can_edit_tenants')) THEN RAISE EXCEPTION 'Unauthorized lease scope' USING ERRCODE='42501'; END IF;
  IF p_proposed_rent IS NOT NULL AND p_proposed_rent <= 0 THEN RAISE EXCEPTION 'Proposed rent must be positive' USING ERRCODE='22023'; END IF;
  IF p_proposed_end_date IS NOT NULL AND p_proposed_end_date <= l.end_date THEN RAISE EXCEPTION 'Proposed end date must extend the current lease' USING ERRCODE='22023'; END IF;
  SELECT * INTO t FROM public.tenants WHERE id=l.tenant_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Lease tenant not found' USING ERRCODE='P0002'; END IF;
  SELECT * INTO v FROM public.lease_renewal_cases WHERE lease_id=l.id AND status IN ('draft','sent','negotiating') LIMIT 1 FOR UPDATE;
  IF FOUND THEN
    UPDATE public.lease_renewal_cases SET proposed_rent=COALESCE(p_proposed_rent,proposed_rent),proposed_end_date=COALESCE(p_proposed_end_date,proposed_end_date),follow_up_at=p_follow_up_at,manager_notes=COALESCE(NULLIF(trim(p_manager_notes),''),manager_notes),updated_at=now() WHERE id=v.id RETURNING * INTO v;
    RETURN v;
  END IF;
  INSERT INTO public.tenant_notices(tenant_id,unit_id,property_id,manager_id,notice_type,title,body,current_rent,new_rent,effective_date,notice_period_days,delivery_method,status)
  VALUES(t.id,l.unit_id,l.property_id,l.manager_id,'lease_renewal','Lease renewal proposal',
    'Your current lease expires on '||l.end_date::text||'. Please review the renewal proposal and respond through your tenant portal.',
    l.monthly_rent,p_proposed_rent,COALESCE(p_proposed_end_date,l.end_date),NULL,'email','draft') RETURNING * INTO n;
  INSERT INTO public.lease_renewal_cases(lease_id,tenant_id,property_id,unit_id,manager_id,notice_id,proposed_rent,proposed_end_date,status,follow_up_at,manager_notes)
  VALUES(l.id,t.id,l.property_id,l.unit_id,l.manager_id,n.id,p_proposed_rent,p_proposed_end_date,'draft',p_follow_up_at,NULLIF(trim(p_manager_notes),'')) RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.create_manager_assurance_review_atomic(p_manager_id uuid DEFAULT auth.uid(), p_close_period_id uuid DEFAULT NULL::uuid, p_audit_pack_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id,v_uid);
  v_ok boolean;
  v_period public.financial_close_periods%ROWTYPE;
  v_pack public.financial_audit_packs%ROWTYPE;
  v_review public.management_assurance_reviews%ROWTYPE;
  v_active integer := 0;
  v_critical integer := 0;
  v_unverified integer := 0;
  v_unmatched integer := 0;
  v_open_work integer := 0;
  v_score integer := 100;
  v_snapshot jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'MANAGER_ONLY') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Assurance scope unauthorized' USING ERRCODE='42501'; END IF;

  IF p_close_period_id IS NOT NULL THEN
    SELECT * INTO v_period FROM public.financial_close_periods WHERE id=p_close_period_id AND manager_id=v_manager;
    IF v_period.id IS NULL THEN RAISE EXCEPTION 'Close period not found' USING ERRCODE='P0002'; END IF;
  END IF;
  IF p_audit_pack_id IS NOT NULL THEN
    SELECT * INTO v_pack FROM public.financial_audit_packs WHERE id=p_audit_pack_id AND manager_id=v_manager;
    IF v_pack.id IS NULL THEN RAISE EXCEPTION 'Audit pack not found' USING ERRCODE='P0002'; END IF;
  END IF;

  SELECT count(*) FILTER (WHERE status IN ('open','in_progress')),
         count(*) FILTER (WHERE status IN ('open','in_progress') AND severity='critical')
    INTO v_active,v_critical
  FROM public.reconciliation_cases WHERE manager_id=v_manager;

  SELECT count(*) INTO v_unverified
  FROM public.landlord_documents
  WHERE manager_id=v_manager AND is_visible=true AND verification_status='unverified';

  SELECT count(*) INTO v_unmatched
  FROM public.bank_transactions
  WHERE manager_id=v_manager AND matched=false AND transaction_date >= CURRENT_DATE-90;

  SELECT count(*) INTO v_open_work
  FROM public.operation_work_items
  WHERE manager_id=v_manager AND status IN ('open','in_progress');

  v_score := GREATEST(0,100 - LEAST(60,v_critical*15) - LEAST(20,v_active*4) - LEAST(10,v_unmatched*2) - LEAST(10,v_unverified*2));

  v_snapshot := jsonb_build_object(
    'generated_at',now(),
    'manager_id',v_manager,
    'period',CASE WHEN v_period.id IS NULL THEN NULL ELSE jsonb_build_object('id',v_period.id,'period_start',v_period.period_start,'period_end',v_period.period_end,'status',v_period.status,'closed_at',v_period.closed_at) END,
    'audit_pack',CASE WHEN v_pack.id IS NULL THEN NULL ELSE jsonb_build_object('id',v_pack.id,'status',v_pack.status,'artifact_sha256',v_pack.artifact_sha256,'generated_at',v_pack.generated_at,'finalized_at',v_pack.finalized_at) END,
    'controls',jsonb_build_object('active_reconciliation_cases',v_active,'critical_reconciliation_cases',v_critical,'unmatched_bank_transactions',v_unmatched,'unverified_documents',v_unverified,'open_work_items',v_open_work),
    'recent_material_actions',COALESCE((SELECT jsonb_agg(jsonb_build_object('action',a.action,'entity_type',a.entity_type,'entity_id',a.entity_id,'created_at',a.created_at,'metadata',a.metadata) ORDER BY a.created_at DESC) FROM (SELECT action,entity_type,entity_id,created_at,metadata FROM public.activity_logs WHERE manager_id=v_manager ORDER BY created_at DESC LIMIT 20) a),'[]'::jsonb)
  );

  SELECT * INTO v_review
  FROM public.management_assurance_reviews
  WHERE manager_id=v_manager AND close_period_id IS NOT DISTINCT FROM p_close_period_id AND status IN ('draft','in_review')
  ORDER BY updated_at DESC LIMIT 1;

  IF v_review.id IS NULL THEN
    INSERT INTO public.management_assurance_reviews(manager_id,close_period_id,audit_pack_id,status,control_score,snapshot)
    VALUES(v_manager,p_close_period_id,p_audit_pack_id,'draft',v_score,v_snapshot)
    RETURNING * INTO v_review;
  ELSE
    UPDATE public.management_assurance_reviews
      SET audit_pack_id=COALESCE(p_audit_pack_id,audit_pack_id),control_score=v_score,snapshot=v_snapshot,updated_at=now()
    WHERE id=v_review.id RETURNING * INTO v_review;
  END IF;

  INSERT INTO public.activity_logs(actor_id,actor_role,actor_email,action,entity_type,entity_id,manager_id,metadata)
  VALUES(v_uid,COALESCE((SELECT role::text FROM public.user_roles WHERE user_id=v_uid AND approval_status='approved' ORDER BY CASE role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 ELSE 4 END LIMIT 1),'system'),auth.jwt()->>'email','assurance_review_created','management_assurance_review',v_review.id,v_manager,jsonb_build_object('control_score',v_score,'close_period_id',p_close_period_id,'audit_pack_id',p_audit_pack_id));

  RETURN jsonb_build_object('review_id',v_review.id,'status',v_review.status,'control_score',v_review.control_score,'snapshot',v_review.snapshot);
END $function$;

CREATE OR REPLACE FUNCTION public.create_physical_invoice_atomic(p_tenant_id uuid, p_invoice_number text, p_invoice_date date, p_due_date date, p_description text, p_amount numeric, p_tax_amount numeric DEFAULT 0, p_line_items jsonb DEFAULT NULL::jsonb, p_notes text DEFAULT NULL::text, p_document_url text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_tenant public.tenants%ROWTYPE; v_id uuid;
BEGIN
  IF auth.role() <> 'authenticated' OR auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_amount <= 0 OR NULLIF(trim(p_invoice_number),'') IS NULL OR NULLIF(trim(p_description),'') IS NULL THEN RAISE EXCEPTION 'Tenant, invoice number, description and positive amount are required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_tenant FROM public.tenants WHERE id=p_tenant_id FOR SHARE;
  IF v_tenant.id IS NULL OR NOT (v_tenant.manager_id=auth.uid() OR public.submanager_allows(v_tenant.manager_id, auth.uid(), 'can_create_invoices')) THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;
  IF EXISTS (SELECT 1 FROM public.physical_invoices WHERE manager_id=v_tenant.manager_id AND invoice_number=p_invoice_number) THEN RAISE EXCEPTION 'Physical invoice number already exists' USING ERRCODE='23505'; END IF;
  INSERT INTO public.physical_invoices(manager_id,tenant_id,unit_id,property_id,invoice_number,invoice_date,due_date,description,amount,tax_amount,total_amount,line_items,notes,document_url,recorded_by)
  VALUES(v_tenant.manager_id,p_tenant_id,v_tenant.unit_id,v_tenant.property_id,p_invoice_number,COALESCE(p_invoice_date,current_date),p_due_date,p_description,round(p_amount,2),round(COALESCE(p_tax_amount,0),2),round(p_amount+COALESCE(p_tax_amount,0),2),p_line_items,p_notes,p_document_url,auth.uid()) RETURNING id INTO v_id;
  RETURN jsonb_build_object('success',true,'id',v_id);
END; $function$;

CREATE OR REPLACE FUNCTION public.create_physical_receipt_atomic(p_tenant_id uuid, p_receipt_number text, p_receipt_date date, p_amount numeric, p_payment_method text, p_reference text DEFAULT NULL::text, p_description text DEFAULT 'Rent payment'::text, p_received_by text DEFAULT NULL::text, p_line_items jsonb DEFAULT NULL::jsonb, p_notes text DEFAULT NULL::text, p_document_url text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_tenant public.tenants%ROWTYPE; v_id uuid;
BEGIN
  IF auth.role() <> 'authenticated' OR auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_amount <= 0 OR NULLIF(trim(p_receipt_number),'') IS NULL THEN RAISE EXCEPTION 'Tenant, receipt number and positive amount are required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_tenant FROM public.tenants WHERE id=p_tenant_id FOR SHARE;
  IF v_tenant.id IS NULL OR NOT (v_tenant.manager_id=auth.uid() OR public.submanager_allows(v_tenant.manager_id, auth.uid(), 'can_record_payments')) THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;
  IF EXISTS (SELECT 1 FROM public.physical_receipts WHERE manager_id=v_tenant.manager_id AND receipt_number=p_receipt_number) THEN RAISE EXCEPTION 'Physical receipt number already exists' USING ERRCODE='23505'; END IF;
  INSERT INTO public.physical_receipts(manager_id,tenant_id,unit_id,property_id,receipt_number,receipt_date,amount,payment_method,reference,description,received_by,line_items,notes,document_url,recorded_by)
  VALUES(v_tenant.manager_id,p_tenant_id,v_tenant.unit_id,v_tenant.property_id,p_receipt_number,COALESCE(p_receipt_date,current_date),round(p_amount,2),COALESCE(NULLIF(p_payment_method,''),'cash'),NULLIF(p_reference,''),COALESCE(NULLIF(p_description,''),'Rent payment'),p_received_by,p_line_items,p_notes,p_document_url,auth.uid()) RETURNING id INTO v_id;
  RETURN jsonb_build_object('success',true,'id',v_id);
END; $function$;

CREATE OR REPLACE FUNCTION public.delete_property_amenity_charge_atomic(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN IF NOT EXISTS(SELECT 1 FROM public.property_amenity_charges a JOIN public.properties p ON p.id=a.property_id WHERE a.id=p_id AND (p.manager_id=auth.uid() OR public.submanager_allows(p.manager_id, auth.uid(), 'MANAGER_ONLY'))) THEN RAISE EXCEPTION 'Amenity charge not found or unauthorized' USING ERRCODE='42501'; END IF; DELETE FROM public.property_amenity_charges WHERE id=p_id; END $function$;

CREATE OR REPLACE FUNCTION public.delete_property_deduction_atomic(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN IF NOT EXISTS(SELECT 1 FROM public.property_deductions d JOIN public.properties p ON p.id=d.property_id WHERE d.id=p_id AND (p.manager_id=auth.uid() OR public.submanager_allows(p.manager_id, auth.uid(), 'MANAGER_ONLY'))) THEN RAISE EXCEPTION 'Deduction not found or unauthorized' USING ERRCODE='42501'; END IF; DELETE FROM public.property_deductions WHERE id=p_id; END $function$;

CREATE OR REPLACE FUNCTION public.escalate_overdue_operation_work_atomic(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_count integer;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_manage_maintenance') INTO v_ok;
 IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Work queue scope unauthorized' USING ERRCODE='42501'; END IF;
 UPDATE public.operation_work_items
 SET priority='critical', escalation_level=GREATEST(escalation_level,1), escalated_at=COALESCE(escalated_at,now()), updated_at=now()
 WHERE manager_id=v_manager AND status IN('open','in_progress') AND sla_due_at IS NOT NULL AND sla_due_at<now() AND priority<>'critical';
 GET DIAGNOSTICS v_count=ROW_COUNT;
 RETURN jsonb_build_object('escalated',v_count);
END $function$;

CREATE OR REPLACE FUNCTION public.get_collection_recovery_communications(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=coalesce(p_manager_id,v_uid); v_ok boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Communication scope unauthorized' USING ERRCODE='42501'; END IF;
  RETURN jsonb_build_object(
    'summary',jsonb_build_object(
      'queued',(SELECT count(*) FROM public.collection_recovery_communications c WHERE c.manager_id=v_manager AND c.status='queued'),
      'failed',(SELECT count(*) FROM public.collection_recovery_communications c WHERE c.manager_id=v_manager AND c.status='failed'),
      'sent_24h',(SELECT count(*) FROM public.collection_recovery_communications c WHERE c.manager_id=v_manager AND c.status='sent' AND c.sent_at>=now()-interval '24 hours'),
      'missed_promises',(SELECT count(*) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage='promise_to_pay' AND c.promise_due_date<current_date AND greatest(0,coalesce((SELECT i.balance_due FROM public.invoices i WHERE i.id=c.invoice_id),0))>0)
    ),
    'queue',coalesce((SELECT jsonb_agg(row_to_json(x) ORDER BY x.scheduled_at,x.created_at) FROM (
      SELECT c.id,c.recovery_case_id,c.channel,c.recipient,c.recipient_name,c.subject,c.message,c.scheduled_at,c.status,c.attempt_count,c.last_error,c.sent_at,i.invoice_number,greatest(0,coalesce(i.balance_due,0)) balance_due
      FROM public.collection_recovery_communications c JOIN public.collection_recovery_cases rc ON rc.id=c.recovery_case_id JOIN public.invoices i ON i.id=rc.invoice_id
      WHERE c.manager_id=v_manager AND c.status IN ('queued','failed')
      ORDER BY c.scheduled_at,c.created_at LIMIT 30
    ) x),'[]'::jsonb),
    'missed',coalesce((SELECT jsonb_agg(row_to_json(x) ORDER BY x.promise_due_date) FROM (
      SELECT c.id,c.invoice_id,c.promise_amount,c.promise_due_date,c.promise_notes,i.invoice_number,greatest(0,coalesce(i.balance_due,0)) balance_due,(current_date-c.promise_due_date) days_late
      FROM public.collection_recovery_cases c JOIN public.invoices i ON i.id=c.invoice_id
      WHERE c.manager_id=v_manager AND c.stage='promise_to_pay' AND c.promise_due_date<current_date AND greatest(0,coalesce(i.balance_due,0))>0
      ORDER BY c.promise_due_date LIMIT 30
    ) x),'[]'::jsonb)
  );
END $function$;

CREATE OR REPLACE FUNCTION public.get_collection_recovery_dashboard(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=coalesce(p_manager_id,v_uid); v_ok boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Collection recovery scope unauthorized' USING ERRCODE='42501'; END IF;
  RETURN jsonb_build_object(
    'summary',jsonb_build_object(
      'active_cases',(SELECT count(*) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage NOT IN ('resolved','closed')),
      'due_today',(SELECT count(*) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage NOT IN ('resolved','closed') AND c.next_action_at::date<=current_date),
      'escalated',(SELECT count(*) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage IN ('escalated','final_notice')),
      'promised',(SELECT count(*) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage='promise_to_pay'),
      'promised_value',(SELECT coalesce(sum(c.promise_amount),0) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage='promise_to_pay')
    ),
    'cases',coalesce((SELECT jsonb_agg(row_to_json(x) ORDER BY x.priority_rank,x.next_action_at NULLS LAST,x.balance_due DESC) FROM (
      SELECT c.id,c.invoice_id,c.stage,c.priority,c.assigned_to,c.next_action_at,c.last_contacted_at,c.promise_amount,c.promise_due_date,c.promise_notes,
        i.invoice_number,i.property_id,i.tenant_id,greatest(0,coalesce(i.balance_due,0)) balance_due,greatest(0,current_date-i.due_date) days_overdue,
        CASE c.priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'normal' THEN 2 ELSE 3 END priority_rank
      FROM public.collection_recovery_cases c JOIN public.invoices i ON i.id=c.invoice_id
      WHERE c.manager_id=v_manager AND c.stage NOT IN ('resolved','closed')
      ORDER BY priority_rank,c.next_action_at NULLS LAST,greatest(0,coalesce(i.balance_due,0)) DESC LIMIT 40
    ) x),'[]'::jsonb)
  );
END $function$;

CREATE OR REPLACE FUNCTION public.get_invoice_payment_instructions(p_invoice_id uuid)
 RETURNS TABLE(account_id uuid, account_label text, payment_method text, paybill_number text, till_number text, bank_name text, bank_account_name text, bank_account_number text, bank_branch text, payment_instructions text, account_reference text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_inv public.invoices%ROWTYPE;
  v_authorized boolean := false;
  v_unit uuid;
BEGIN
  SELECT * INTO v_inv FROM public.invoices WHERE id = p_invoice_id;
  IF v_inv.id IS NULL THEN
    RETURN;
  END IF;
  v_unit := COALESCE(v_inv.unit_id, (SELECT l.unit_id FROM public.leases l WHERE l.id = v_inv.lease_id));

  IF v_uid IS NOT NULL THEN
    IF v_inv.tenant_id IN (SELECT public.caller_tenant_ids()) THEN
      v_authorized := true;
    ELSIF v_inv.manager_id = v_uid THEN
      v_authorized := true;
    ELSIF v_inv.property_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.properties p
      WHERE p.id = v_inv.property_id
        AND (
          p.manager_id = v_uid
          OR public.submanager_allows(p.manager_id, v_uid, 'can_view_invoices')
        )
    ) THEN
      v_authorized := true;
    ELSIF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = v_uid AND role = 'webhost') THEN
      v_authorized := true;
    ELSIF v_unit IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.payer_unit_links pul
      JOIN public.payment_parties pp ON pp.id = pul.payer_party_id
      WHERE pp.user_id = v_uid AND pul.unit_id = v_unit AND pul.is_active
    ) THEN
      v_authorized := true;
    END IF;
  END IF;

  IF NOT v_authorized THEN
    RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501';
  END IF;

  RETURN QUERY
  SELECT a.id,a.account_label,a.payment_method,a.paybill_number,a.till_number,a.bank_name,a.bank_account_name,a.bank_account_number,a.bank_branch,a.payment_instructions,
         COALESCE(a.account_reference,(SELECT u.unit_number FROM public.units u WHERE u.id = v_unit))
  FROM public.get_effective_payment_collection_account(p_invoice_id) a;
END $function$;

CREATE OR REPLACE FUNCTION public.get_manager_assurance_reviews(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_result jsonb;
BEGIN
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'MANAGER_ONLY') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Assurance scope unauthorized' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',r.id,'close_period_id',r.close_period_id,'audit_pack_id',r.audit_pack_id,'status',r.status,'control_score',r.control_score,'snapshot',r.snapshot,'reviewer_id',r.reviewer_id,'reviewed_at',r.reviewed_at,'decision_note',r.decision_note,'created_at',r.created_at,'updated_at',r.updated_at) ORDER BY r.updated_at DESC),'[]'::jsonb) INTO v_result
  FROM public.management_assurance_reviews r WHERE r.manager_id=v_manager;
  RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_manager_controlled_statements(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_result jsonb;
BEGIN
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Statement scope unauthorized' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(jsonb_agg(to_jsonb(s) ORDER BY s.period_end DESC,s.statement_type), '[]'::jsonb) INTO v_result
  FROM public.controlled_statement_releases s WHERE s.manager_id=v_manager AND s.status IN ('draft','released');
  RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_manager_dashboard_stats(p_manager_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_invoices')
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
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_executive_portfolio_intelligence(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id, v_uid);
  v_allowed boolean;
  v_units integer := 0;
  v_occupied integer := 0;
  v_vacant integer := 0;
  v_billed numeric := 0;
  v_collected numeric := 0;
  v_overdue numeric := 0;
  v_urgent_maintenance integer := 0;
  v_open_maintenance integer := 0;
  v_expiring_30 integer := 0;
  v_active_work integer := 0;
  v_breached_work integer := 0;
  v_vacancy_rate numeric := 0;
  v_collection_rate numeric := 0;
  v_overdue_rate numeric := 0;
  v_risk_score integer := 0;
  v_health_score integer := 100;
  v_risk_level text;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager = v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN RAISE EXCEPTION 'Executive portfolio scope unauthorized' USING ERRCODE='42501'; END IF;

  SELECT COALESCE(sum(p.units),0)::integer,
         COALESCE(sum(p.occupied),0)::integer
    INTO v_units, v_occupied
  FROM public.properties p
  WHERE p.manager_id=v_manager AND p.status='active';
  v_vacant := GREATEST(0, v_units-v_occupied);
  v_vacancy_rate := CASE WHEN v_units=0 THEN 0 ELSE round(v_vacant*100.0/v_units,1) END;

  SELECT COALESCE(sum(i.amount),0), COALESCE(sum(COALESCE(i.paid_amount,0)),0),
         COALESCE(sum(COALESCE(i.balance_due,0)) FILTER(WHERE i.status='overdue'),0)
    INTO v_billed, v_collected, v_overdue
  FROM public.invoices i
  WHERE i.manager_id=v_manager
    AND i.due_date >= date_trunc('month',current_date)::date - interval '2 months'
    AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date;
  v_collection_rate := CASE WHEN v_billed=0 THEN 100 ELSE round(v_collected*100.0/v_billed,1) END;
  v_overdue_rate := CASE WHEN v_billed=0 THEN 0 ELSE round(v_overdue*100.0/v_billed,1) END;

  SELECT count(*) FILTER(WHERE m.status IN('open','pending','in_progress')),
         count(*) FILTER(WHERE m.status IN('open','pending','in_progress') AND m.priority IN('urgent','critical'))
    INTO v_open_maintenance, v_urgent_maintenance
  FROM public.maintenance_requests m WHERE m.manager_id=v_manager;

  SELECT count(*) INTO v_expiring_30
  FROM public.leases l
  WHERE l.manager_id=v_manager AND l.status='active' AND l.end_date BETWEEN current_date AND current_date+30;

  SELECT count(*) FILTER(WHERE w.status IN('open','in_progress')),
         count(*) FILTER(WHERE w.status IN('open','in_progress') AND w.sla_due_at < now())
    INTO v_active_work, v_breached_work
  FROM public.operation_work_items w WHERE w.manager_id=v_manager;

  -- Risk is deliberately explainable: cash 35%, vacancy 20%, service 20%, SLA 15%, lease renewal 10%.
  v_risk_score := LEAST(100, GREATEST(0,
    round(GREATEST(0,100-v_collection_rate)*0.35
      + LEAST(100,v_vacancy_rate*2.0)*0.20
      + LEAST(100,v_urgent_maintenance*12 + GREATEST(0,v_open_maintenance-5)*3)*0.20
      + CASE WHEN v_active_work=0 THEN 0 ELSE LEAST(100,v_breached_work*15.0/v_active_work*100)*0.15 END
      + LEAST(100,v_expiring_30*5.0)*0.10)::integer
  ));
  v_health_score := 100-v_risk_score;
  v_risk_level := CASE WHEN v_risk_score >= 70 THEN 'high' WHEN v_risk_score >= 40 THEN 'medium' ELSE 'low' END;

  SELECT jsonb_build_object(
    'health_score',v_health_score,
    'risk_score',v_risk_score,
    'risk_level',v_risk_level,
    'metrics',jsonb_build_object(
      'units',v_units,'occupied_units',v_occupied,'vacant_units',v_vacant,'vacancy_rate',v_vacancy_rate,
      'collection_rate',v_collection_rate,'overdue_balance',v_overdue,'overdue_rate',v_overdue_rate,
      'urgent_maintenance',v_urgent_maintenance,'open_maintenance',v_open_maintenance,
      'leases_expiring_30d',v_expiring_30,'active_work',v_active_work,'sla_breached',v_breached_work
    ),
    'drivers',jsonb_build_array(
      jsonb_build_object('key','collections','label','Collections','score',LEAST(100,GREATEST(0,round(GREATEST(0,100-v_collection_rate)))),'detail',CASE WHEN v_collection_rate < 80 THEN 'Collection performance requires attention' ELSE 'Collections are within a healthy range' END),
      jsonb_build_object('key','vacancy','label','Vacancy','score',LEAST(100,round(v_vacancy_rate*2.0)),'detail',CASE WHEN v_vacancy_rate > 10 THEN 'Vacancy is materially affecting portfolio utilisation' ELSE 'Vacancy remains controlled' END),
      jsonb_build_object('key','service','label','Maintenance','score',LEAST(100,v_urgent_maintenance*12 + GREATEST(0,v_open_maintenance-5)*3),'detail',CASE WHEN v_urgent_maintenance > 0 THEN 'Urgent maintenance requires management attention' ELSE 'No urgent maintenance pressure detected' END),
      jsonb_build_object('key','sla','label','SLA','score',CASE WHEN v_active_work=0 THEN 0 ELSE LEAST(100,round(v_breached_work*100.0/v_active_work)) END,'detail',CASE WHEN v_breached_work > 0 THEN 'Operational work is breaching SLA' ELSE 'No active SLA breach detected' END),
      jsonb_build_object('key','renewals','label','Renewals','score',LEAST(100,round(v_expiring_30*5.0)),'detail',CASE WHEN v_expiring_30 > 0 THEN 'Leases need renewal decisions within 30 days' ELSE 'No near-term lease renewal pressure detected' END)
    ),
    'actions',jsonb_build_array(
      CASE WHEN v_overdue > 0 THEN jsonb_build_object('priority','high','title','Recover overdue balances','detail',to_char(v_overdue,'FM999G999G999D00') || ' overdue across the portfolio') ELSE NULL END,
      CASE WHEN v_vacant > 0 THEN jsonb_build_object('priority',CASE WHEN v_vacancy_rate > 10 THEN 'high' ELSE 'medium' END,'title','Reduce vacancy','detail',v_vacant || ' vacant unit(s) currently') ELSE NULL END,
      CASE WHEN v_urgent_maintenance > 0 THEN jsonb_build_object('priority','high','title','Resolve urgent maintenance','detail',v_urgent_maintenance || ' urgent/critical request(s) open') ELSE NULL END,
      CASE WHEN v_breached_work > 0 THEN jsonb_build_object('priority','high','title','Clear SLA breaches','detail',v_breached_work || ' active work item(s) are overdue') ELSE NULL END,
      CASE WHEN v_expiring_30 > 0 THEN jsonb_build_object('priority','medium','title','Decide lease renewals','detail',v_expiring_30 || ' active lease(s) expire within 30 days') ELSE NULL END
    )
  ) INTO v_result;

  -- Remove null action entries while preserving an empty array when there is no action.
  v_result := jsonb_set(v_result,'{actions}',COALESCE((SELECT jsonb_agg(a) FROM jsonb_array_elements(v_result->'actions') a WHERE a IS NOT NULL AND a <> 'null'::jsonb),'[]'::jsonb));
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_issued_payment_receipts(p_manager_id uuid DEFAULT auth.uid())
 RETURNS TABLE(receipt_id uuid, receipt_number text, issued_at timestamp with time zone, total_amount numeric, payer_name text, payer_type text, payer_phone text, payer_email text, payment_method text, payment_reference text, transaction_status text, property_id uuid, property_name text, unit_id uuid, unit_number text, invoice_count integer, allocation_count integer, allocated_amount numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid:=auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_manager_id IS NULL THEN p_manager_id:=v_uid; END IF;
  IF v_uid<>p_manager_id AND NOT public.submanager_allows(p_manager_id, v_uid, 'can_view_invoices') THEN
    RAISE EXCEPTION 'Receipt scope unauthorized' USING ERRCODE='42501';
  END IF;

  RETURN QUERY
  SELECT
    r.id,
    r.receipt_number,
    r.issued_at,
    r.total_amount,
    COALESCE(pp.display_name,'Unknown payer'),
    pp.party_type,
    pp.phone,
    pp.email,
    pt.payment_type,
    COALESCE(pt.mpesa_receipt_number,pt.bank_reference,pt.checkout_request_id::text),
    pt.status,
    MAX(pa.property_id) FILTER (WHERE pa.property_id IS NOT NULL),
    MAX(p.name) FILTER (WHERE p.name IS NOT NULL),
    MAX(pa.unit_id) FILTER (WHERE pa.unit_id IS NOT NULL),
    MAX(u.unit_number) FILTER (WHERE u.unit_number IS NOT NULL),
    COUNT(DISTINCT pa.invoice_id)::integer,
    COUNT(pa.id)::integer,
    COALESCE(SUM(pa.allocated_amount),0)
  FROM public.issued_payment_receipts r
  JOIN public.payment_transactions pt ON pt.id=r.transaction_id
  LEFT JOIN public.payment_parties pp ON pp.id=r.payer_party_id
  LEFT JOIN public.payment_allocations pa ON pa.transaction_id=pt.id
  LEFT JOIN public.properties p ON p.id=pa.property_id
  LEFT JOIN public.units u ON u.id=pa.unit_id
  WHERE pt.manager_id=p_manager_id
  GROUP BY r.id,r.receipt_number,r.issued_at,r.total_amount,pp.display_name,pp.party_type,pp.phone,pp.email,pt.payment_type,pt.mpesa_receipt_number,pt.bank_reference,pt.checkout_request_id,pt.status
  ORDER BY r.issued_at DESC;
END $function$;

CREATE OR REPLACE FUNCTION public.get_manager_lease_renewal_pipeline()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE uid uuid:=auth.uid();
BEGIN
  IF uid IS NULL OR auth.role()<>'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  RETURN COALESCE((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.end_date ASC) FROM (
    SELECT c.id,c.lease_id,c.tenant_id,c.property_id,c.unit_id,c.notice_id,c.proposed_rent,c.proposed_end_date,c.status,c.tenant_decision,c.tenant_decision_at,c.follow_up_at,c.manager_notes,c.created_at,c.updated_at,
      l.end_date,l.monthly_rent,l.property,l.unit,coalesce(t.name,'Tenant') tenant_name,coalesce(p.name,l.property) property_name,
      CASE WHEN l.end_date < current_date THEN 0 ELSE (l.end_date-current_date) END days_to_expiry
    FROM public.lease_renewal_cases c JOIN public.leases l ON l.id=c.lease_id LEFT JOIN public.tenants t ON t.id=c.tenant_id LEFT JOIN public.properties p ON p.id=c.property_id
    WHERE c.manager_id=uid OR public.submanager_allows(c.manager_id, uid, 'can_view_leases')
  ) x), '[]'::jsonb);
END $function$;

CREATE OR REPLACE FUNCTION public.get_manager_management_analytics(p_manager_id uuid DEFAULT auth.uid(), p_months integer DEFAULT 6)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id, v_uid);
  v_months integer := LEAST(GREATEST(COALESCE(p_months, 6), 3), 12);
  v_allowed boolean;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager = v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN RAISE EXCEPTION 'Management analytics scope unauthorized' USING ERRCODE='42501'; END IF;

  SELECT jsonb_build_object(
    'period_months', v_months,
    'portfolio', jsonb_build_object(
      'properties', (SELECT count(*) FROM public.properties p WHERE p.manager_id=v_manager AND p.status='active'),
      'units', COALESCE((SELECT sum(p.units) FROM public.properties p WHERE p.manager_id=v_manager AND p.status='active'),0),
      'occupied_units', COALESCE((SELECT sum(p.occupied) FROM public.properties p WHERE p.manager_id=v_manager AND p.status='active'),0),
      'vacant_units', GREATEST(0, COALESCE((SELECT sum(p.units-p.occupied) FROM public.properties p WHERE p.manager_id=v_manager AND p.status='active'),0))
    ),
    'collections', jsonb_build_object(
      'billed', COALESCE((SELECT sum(i.amount) FROM public.invoices i WHERE i.manager_id=v_manager AND i.due_date >= date_trunc('month',current_date)::date - ((v_months-1) || ' months')::interval AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date),0),
      'collected', COALESCE((SELECT sum(COALESCE(i.paid_amount,0)) FROM public.invoices i WHERE i.manager_id=v_manager AND i.due_date >= date_trunc('month',current_date)::date - ((v_months-1) || ' months')::interval AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date),0),
      'overdue_balance', COALESCE((SELECT sum(COALESCE(i.balance_due,0)) FROM public.invoices i WHERE i.manager_id=v_manager AND i.status='overdue'),0)
    ),
    'operations', jsonb_build_object(
      'maintenance_open', (SELECT count(*) FROM public.maintenance_requests m WHERE m.manager_id=v_manager AND m.status IN('open','pending','in_progress')),
      'maintenance_urgent', (SELECT count(*) FROM public.maintenance_requests m WHERE m.manager_id=v_manager AND m.status IN('open','pending','in_progress') AND m.priority IN('urgent','critical')),
      'leases_expiring_30d', (SELECT count(*) FROM public.leases l WHERE l.manager_id=v_manager AND l.status='active' AND l.end_date BETWEEN current_date AND current_date+30),
      'work_active', (SELECT count(*) FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.status IN('open','in_progress')),
      'work_sla_breached', (SELECT count(*) FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.status IN('open','in_progress') AND w.sla_due_at < now()),
      'work_completed_30d', (SELECT count(*) FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.status='completed' AND w.completed_at >= now()-interval '30 days')
    ),
    'monthly_collections', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('month',x.month,'billed',x.billed,'collected',x.collected,'collection_rate',CASE WHEN x.billed=0 THEN 0 ELSE round((x.collected*100)/x.billed,1) END) ORDER BY x.month)
      FROM (
        SELECT date_trunc('month',i.due_date)::date AS month,
          sum(i.amount) AS billed,
          sum(COALESCE(i.paid_amount,0)) AS collected
        FROM public.invoices i
        WHERE i.manager_id=v_manager
          AND i.due_date >= date_trunc('month',current_date)::date - ((v_months-1) || ' months')::interval
          AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date
        GROUP BY 1
      ) x
    ),'[]'::jsonb),
    'work_performance', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('id',x.id,'name',x.name,'role',x.role,'active',x.active_count,'breached',x.breached_count,'completed_30d',x.completed_30d,'avg_completion_days',x.avg_completion_days) ORDER BY x.active_count DESC,x.name)
      FROM (
        SELECT m.id,m.name,m.role,
          count(w.id) FILTER(WHERE w.status IN('open','in_progress')) active_count,
          count(w.id) FILTER(WHERE w.status IN('open','in_progress') AND w.sla_due_at < now()) breached_count,
          count(w.id) FILTER(WHERE w.status='completed' AND w.completed_at >= now()-interval '30 days') completed_30d,
          round(avg(EXTRACT(EPOCH FROM (w.completed_at-w.created_at))/86400.0) FILTER(WHERE w.status='completed' AND w.completed_at >= now()-interval '30 days')::numeric,1) avg_completion_days
        FROM (
          SELECT v_manager id,'manager' role,COALESCE(p.full_name,p.email,'Manager') name FROM public.profiles p WHERE p.id=v_manager
          UNION ALL
          SELECT ms.submanager_user_id id,'submanager' role,COALESCE(p.full_name,p.email,'Submanager') name
          FROM public.manager_submanagers ms LEFT JOIN public.profiles p ON p.id=ms.submanager_user_id
          WHERE ms.manager_id=v_manager
        ) m
        LEFT JOIN public.operation_work_items w ON w.manager_id=v_manager AND w.assigned_to=m.id
        GROUP BY m.id,m.name,m.role
      ) x
    ),'[]'::jsonb)
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_portfolio_financial_intelligence(p_manager_id uuid DEFAULT auth.uid(), p_months integer DEFAULT 6)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id, v_uid);
  v_allowed boolean;
  v_billed numeric := 0;
  v_collected numeric := 0;
  v_expenses numeric := 0;
  v_overdue numeric := 0;
  v_arrears_0_30 numeric := 0;
  v_arrears_31_60 numeric := 0;
  v_arrears_61_90 numeric := 0;
  v_arrears_90_plus numeric := 0;
  v_avg_monthly_net numeric := 0;
  v_forecast_3m numeric := 0;
  v_collection_rate numeric := 0;
  v_expense_ratio numeric := 0;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_months < 1 OR p_months > 24 THEN RAISE EXCEPTION 'Months must be between 1 and 24'; END IF;
  SELECT v_manager = v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN RAISE EXCEPTION 'Financial intelligence scope unauthorized' USING ERRCODE='42501'; END IF;

  SELECT COALESCE(sum(i.amount),0), COALESCE(sum(COALESCE(i.paid_amount,0)),0),
         COALESCE(sum(COALESCE(i.balance_due,0)) FILTER(WHERE i.status='overdue'),0)
    INTO v_billed,v_collected,v_overdue
  FROM public.invoices i
  WHERE i.manager_id=v_manager
    AND i.due_date >= (date_trunc('month',current_date)-make_interval(months=>p_months))::date
    AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date;

  SELECT COALESCE(sum(e.amount),0) INTO v_expenses
  FROM public.expenditures e
  WHERE e.manager_id=v_manager
    AND to_date(e.month,'YYYY-MM') >= (date_trunc('month',current_date)-make_interval(months=>p_months))::date
    AND to_date(e.month,'YYYY-MM') < (date_trunc('month',current_date)+interval '1 month')::date;

  SELECT
    COALESCE(sum(COALESCE(i.balance_due,0)) FILTER(WHERE current_date-i.due_date BETWEEN 0 AND 30),0),
    COALESCE(sum(COALESCE(i.balance_due,0)) FILTER(WHERE current_date-i.due_date BETWEEN 31 AND 60),0),
    COALESCE(sum(COALESCE(i.balance_due,0)) FILTER(WHERE current_date-i.due_date BETWEEN 61 AND 90),0),
    COALESCE(sum(COALESCE(i.balance_due,0)) FILTER(WHERE current_date-i.due_date > 90),0)
  INTO v_arrears_0_30,v_arrears_31_60,v_arrears_61_90,v_arrears_90_plus
  FROM public.invoices i
  WHERE i.manager_id=v_manager AND i.status='overdue' AND COALESCE(i.balance_due,0)>0;

  v_collection_rate := CASE WHEN v_billed=0 THEN 100 ELSE round(v_collected*100/v_billed,1) END;
  v_expense_ratio := CASE WHEN v_collected=0 THEN 0 ELSE round(v_expenses*100/v_collected,1) END;
  v_avg_monthly_net := round((v_collected-v_expenses)/p_months,2);
  v_forecast_3m := round(v_avg_monthly_net*3,2);

  SELECT jsonb_build_object(
    'period_months',p_months,
    'summary',jsonb_build_object('billed',v_billed,'collected',v_collected,'expenses',v_expenses,'net_cash',v_collected-v_expenses,'collection_rate',v_collection_rate,'expense_ratio',v_expense_ratio,'overdue_balance',v_overdue,'avg_monthly_net',v_avg_monthly_net,'forecast_3m_net',v_forecast_3m),
    'arrears_aging',jsonb_build_object('0_30',v_arrears_0_30,'31_60',v_arrears_31_60,'61_90',v_arrears_61_90,'90_plus',v_arrears_90_plus),
    'property_performance',COALESCE((SELECT jsonb_agg(row_to_json(n) ORDER BY n.net_cash DESC) FROM (
      SELECT p.id,p.name,p.address,
        COALESCE((SELECT sum(i.amount) FROM public.invoices i WHERE i.property_id=p.id AND i.due_date >= (date_trunc('month',current_date)-make_interval(months=>p_months))::date AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date),0) billed,
        COALESCE((SELECT sum(COALESCE(i.paid_amount,0)) FROM public.invoices i WHERE i.property_id=p.id AND i.due_date >= (date_trunc('month',current_date)-make_interval(months=>p_months))::date AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date),0) collected,
        COALESCE((SELECT sum(e.amount) FROM public.expenditures e WHERE e.property_id=p.id AND to_date(e.month,'YYYY-MM') >= (date_trunc('month',current_date)-make_interval(months=>p_months))::date AND to_date(e.month,'YYYY-MM') < (date_trunc('month',current_date)+interval '1 month')::date),0) expenses
      FROM public.properties p WHERE p.manager_id=v_manager AND p.status='active'
    ) x CROSS JOIN LATERAL (SELECT x.*, round(x.collected-x.expenses,2) net_cash) n), '[]'::jsonb),
    'cash_flow_forecast',jsonb_build_object('method','historical average collected minus expenses','monthly_net',v_avg_monthly_net,'next_3_months_net',v_forecast_3m)
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_recent_activity(p_manager_id uuid, p_limit integer DEFAULT 20)
 RETURNS TABLE(id uuid, action text, description text, entity_type text, entity_id uuid, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  -- Security validation
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid() 
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_activity_logs') THEN
      RAISE EXCEPTION 'Unauthorized: Cannot access activity logs for manager %', p_manager_id USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN QUERY
  SELECT 
    a.id,
    a.action,
    a.description,
    a.entity_type,
    a.entity_id,
    a.created_at
  FROM activity_logs a
  WHERE a.actor_id = p_manager_id
  ORDER BY a.created_at DESC
  LIMIT p_limit;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_reconciliation_command_center(p_manager_id uuid DEFAULT auth.uid(), p_status text DEFAULT 'active'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Reconciliation scope unauthorized' USING ERRCODE='42501'; END IF;
  SELECT jsonb_build_object(
    'summary',jsonb_build_object(
      'active',count(*) FILTER (WHERE c.status IN ('open','in_progress')),
      'critical',count(*) FILTER (WHERE c.status IN ('open','in_progress') AND c.severity='critical'),
      'high',count(*) FILTER (WHERE c.status IN ('open','in_progress') AND c.severity='high'),
      'medium',count(*) FILTER (WHERE c.status IN ('open','in_progress') AND c.severity='medium'),
      'low',count(*) FILTER (WHERE c.status IN ('open','in_progress') AND c.severity='low'),
      'resolved_30d',count(*) FILTER (WHERE c.status='resolved' AND c.resolved_at>=now()-interval '30 days')
    ),
    'cases',coalesce(jsonb_agg(jsonb_build_object('id',c.id,'issue_type',c.issue_type,'source_id',c.source_id,'title',c.title,'description',c.description,'severity',c.severity,'status',c.status,'due_at',c.due_at,'work_item_id',c.work_item_id,'evidence_document_id',c.evidence_document_id,'detected_at',c.detected_at,'resolved_at',c.resolved_at,'resolution_note',c.resolution_note,'context',c.context,'updated_at',c.updated_at) ORDER BY CASE c.severity WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END,c.due_at NULLS LAST,c.updated_at DESC),'[]'::jsonb)
  ) INTO v_result
  FROM public.reconciliation_cases c
  WHERE c.manager_id=v_manager AND (p_status='all' OR (p_status='active' AND c.status IN ('open','in_progress')) OR c.status=p_status);
  RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_manager_revenue_leakage_intelligence(p_manager_id uuid DEFAULT auth.uid(), p_months integer DEFAULT 6)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id, v_uid);
  v_allowed boolean;
  v_billed numeric := 0;
  v_collected numeric := 0;
  v_outstanding numeric := 0;
  v_underpaid numeric := 0;
  v_unallocated numeric := 0;
  v_persistent_arrears numeric := 0;
  v_persistent_count integer := 0;
  v_payment_count integer := 0;
  v_top_payer numeric := 0;
  v_concentration numeric := 0;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_months < 1 OR p_months > 24 THEN RAISE EXCEPTION 'Months must be between 1 and 24'; END IF;
  SELECT v_manager = v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN RAISE EXCEPTION 'Revenue leakage scope unauthorized' USING ERRCODE='42501'; END IF;

  SELECT COALESCE(sum(COALESCE(i.original_amount,i.amount)),0),
         COALESCE(sum(COALESCE(i.paid_amount,0)),0),
         COALESCE(sum(GREATEST(0,COALESCE(i.balance_due,COALESCE(i.amount,0)-COALESCE(i.paid_amount,0)))),0)
    INTO v_billed,v_collected,v_outstanding
  FROM public.invoices i
  WHERE i.manager_id=v_manager
    AND i.due_date >= (date_trunc('month',current_date)-make_interval(months=>p_months))::date
    AND i.due_date < (date_trunc('month',current_date)+interval '1 month')::date;

  SELECT COALESCE(sum(GREATEST(0,COALESCE(i.balance_due,0))) FILTER(WHERE i.status IN ('overdue','pending','unpaid','partially_paid')),0)
    INTO v_underpaid
  FROM public.invoices i
  WHERE i.manager_id=v_manager AND COALESCE(i.balance_due,0)>0 AND i.due_date < current_date;

  SELECT COALESCE(sum(GREATEST(0,pt.amount-COALESCE(a.allocated,0))),0)
    INTO v_unallocated
  FROM public.payment_transactions pt
  LEFT JOIN LATERAL (
    SELECT sum(pa.allocated_amount) allocated FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id
  ) a ON true
  WHERE pt.manager_id=v_manager AND pt.status='completed' AND pt.created_at >= (date_trunc('month',current_date)-make_interval(months=>p_months));

  SELECT COALESCE(sum(greatest(0,coalesce(i.balance_due,0))),0), count(*)
    INTO v_persistent_arrears,v_persistent_count
  FROM public.invoices i
  WHERE i.manager_id=v_manager AND COALESCE(i.balance_due,0)>0 AND i.status='overdue'
    AND i.due_date <= current_date-60;

  SELECT count(*), COALESCE(max(p.total_paid),0)
    INTO v_payment_count,v_top_payer
  FROM (
    SELECT pt.payer_party_id, sum(pt.amount) total_paid
    FROM public.payment_transactions pt
    WHERE pt.manager_id=v_manager AND pt.status='completed'
      AND pt.created_at >= (date_trunc('month',current_date)-make_interval(months=>p_months))
      AND pt.payer_party_id IS NOT NULL
    GROUP BY pt.payer_party_id
  ) p;
  v_concentration := CASE WHEN v_collected=0 THEN 0 ELSE round(v_top_payer*100/v_collected,1) END;

  RETURN jsonb_build_object(
    'period_months',p_months,
    'summary',jsonb_build_object(
      'billed',v_billed,'collected',v_collected,'outstanding',v_outstanding,
      'overdue_due_balance',v_underpaid,'unallocated_completed_payments',v_unallocated,
      'persistent_60d_arrears',v_persistent_arrears,'persistent_60d_invoice_count',v_persistent_count,
      'payment_count',v_payment_count,'top_payer_share_pct',v_concentration
    ),
    'receivables',COALESCE((SELECT jsonb_agg(row_to_json(r) ORDER BY r.balance_due DESC) FROM (
      SELECT i.id,i.invoice_number,i.property_id,i.tenant_id,i.due_date,
        COALESCE(i.original_amount,i.amount) original_amount,
        COALESCE(i.paid_amount,0) paid_amount,
        GREATEST(0,COALESCE(i.balance_due,COALESCE(i.amount,0)-COALESCE(i.paid_amount,0))) balance_due,
        GREATEST(0,current_date-i.due_date) days_overdue,
        CASE WHEN current_date-i.due_date>90 THEN '90_plus' WHEN current_date-i.due_date>60 THEN '61_90' WHEN current_date-i.due_date>30 THEN '31_60' ELSE '0_30' END ageing_band
      FROM public.invoices i
      WHERE i.manager_id=v_manager AND COALESCE(i.balance_due,0)>0 AND i.due_date<current_date
      ORDER BY COALESCE(i.balance_due,0) DESC LIMIT 25
    ) r),'[]'::jsonb),
    'property_leakage',COALESCE((SELECT jsonb_agg(row_to_json(x) ORDER BY x.leakage DESC) FROM (
      SELECT p.id,p.name,
        COALESCE((SELECT sum(GREATEST(0,COALESCE(i.balance_due,0))) FROM public.invoices i WHERE i.property_id=p.id AND COALESCE(i.balance_due,0)>0 AND i.due_date<current_date),0) leakage,
        COALESCE((SELECT count(*) FROM public.invoices i WHERE i.property_id=p.id AND COALESCE(i.balance_due,0)>0 AND i.due_date<current_date),0) open_receivables,
        COALESCE((SELECT sum(pt.amount) FROM public.payment_transactions pt WHERE pt.property_id=p.id AND pt.manager_id=v_manager AND pt.status='completed' AND pt.created_at >= (date_trunc('month',current_date)-make_interval(months=>p_months))),0) collected
      FROM public.properties p WHERE p.manager_id=v_manager AND p.status='active'
    ) x),'[]'::jsonb),
    'actions',COALESCE((SELECT jsonb_agg(a.action) FROM (
      SELECT jsonb_build_object('key','overdue_recovery','priority',CASE WHEN v_underpaid>v_billed*0.15 THEN 'high' ELSE 'medium' END,'title','Recover overdue receivables','detail',to_char(v_underpaid,'FM999,999,990.00')||' remains due on invoices past their due date.') action WHERE v_underpaid>0
      UNION ALL SELECT jsonb_build_object('key','allocation_recovery','priority','high','title','Resolve unallocated payments','detail',to_char(v_unallocated,'FM999,999,990.00')||' of completed payment value is not allocated to invoices.') WHERE v_unallocated>0
      UNION ALL SELECT jsonb_build_object('key','persistent_arrears','priority','high','title','Escalate persistent arrears','detail',v_persistent_count||' overdue invoices have remained unpaid for more than 60 days.') WHERE v_persistent_arrears>0
      UNION ALL SELECT jsonb_build_object('key','payer_concentration','priority','medium','title','Review payer concentration','detail','The largest payer represents '||to_char(v_concentration,'FM990.0')||'% of collected value in the selected period.') WHERE v_concentration>=40
    ) a),'[]'::jsonb)
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_tenant_experience_intelligence(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id, v_uid);
  v_allowed boolean;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL OR auth.role() <> 'authenticated' THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;

  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN
    RAISE EXCEPTION 'Tenant experience scope unauthorized' USING ERRCODE='42501';
  END IF;

  WITH tenant_base AS (
    SELECT
      t.id AS tenant_id,
      t.name AS tenant_name,
      t.email,
      t.phone,
      t.property_id,
      t.unit_id,
      COALESCE(t.property,'') AS property_name,
      COALESCE(t.unit,'') AS unit_name,
      l.end_date,
      COALESCE((SELECT count(*) FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager
          AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_email=t.email))
          AND m.requested_date >= current_date-90),0)::integer AS maintenance_90d,
      COALESCE((SELECT count(*) FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager
          AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_email=t.email))
          AND m.status IN ('open','in_progress')),0)::integer AS open_maintenance,
      COALESCE((SELECT count(*) FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager
          AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_email=t.email))
          AND m.status IN ('open','in_progress')
          AND m.requested_date < current_date-7),0)::integer AS aged_maintenance,
      COALESCE((SELECT avg(EXTRACT(EPOCH FROM (m.completion_date::timestamp - m.requested_date::timestamp))/86400.0)
        FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager
          AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_email=t.email))
          AND m.status='completed'
          AND m.completion_date IS NOT NULL
          AND m.requested_date >= current_date-90),0)::numeric AS avg_resolution_days,
      COALESCE((SELECT avg(m.tenant_rating)
        FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager
          AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_email=t.email))
          AND m.tenant_rating IS NOT NULL
          AND m.requested_date >= current_date-180),0)::numeric AS tenant_rating_avg,
      COALESCE((SELECT count(*) FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager
          AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_email=t.email))
          AND m.tenant_rating IS NOT NULL AND m.tenant_rating <= 2
          AND m.requested_date >= current_date-180),0)::integer AS low_ratings,
      COALESCE((SELECT count(*) FROM public.messages msg
        WHERE msg.manager_id=v_manager AND msg.tenant_id=t.id
          AND msg.sender_role='tenant' AND msg.created_at >= now()-interval '90 days'),0)::integer AS tenant_messages_90d,
      COALESCE((SELECT count(*) FROM public.messages msg
        WHERE msg.manager_id=v_manager AND msg.tenant_id=t.id
          AND msg.sender_role='tenant' AND COALESCE(msg.is_read,false)=false),0)::integer AS unread_tenant_messages,
      COALESCE((SELECT count(*) FROM public.tenant_notices n
        WHERE n.manager_id=v_manager AND n.tenant_id=t.id
          AND n.created_at >= now()-interval '90 days'),0)::integer AS notices_90d,
      COALESCE((SELECT count(*) FROM public.tenant_notices n
        WHERE n.manager_id=v_manager AND n.tenant_id=t.id
          AND COALESCE(n.tenant_acknowledged,false)=false
          AND n.sent_at IS NOT NULL),0)::integer AS unacknowledged_notices,
      COALESCE((SELECT sum(COALESCE(i.balance_due,0)) FROM public.invoices i
        WHERE i.tenant_id=t.id AND i.manager_id=v_manager AND i.status='overdue' AND COALESCE(i.balance_due,0)>0),0) AS overdue_balance,
      COALESCE((SELECT count(*) FROM public.invoices i
        WHERE i.tenant_id=t.id AND i.manager_id=v_manager AND i.status='overdue' AND COALESCE(i.balance_due,0)>0),0)::integer AS overdue_count
    FROM public.tenants t
    LEFT JOIN LATERAL (
      SELECT l1.end_date
      FROM public.leases l1
      WHERE l1.tenant_id=t.id AND l1.manager_id=v_manager AND l1.status IN ('active','expiring')
      ORDER BY l1.end_date DESC LIMIT 1
    ) l ON true
    WHERE t.manager_id=v_manager AND t.status='active'
  ), scored AS (
    SELECT b.*,
      GREATEST(0, LEAST(100,
        100
        - LEAST(25, b.aged_maintenance*8 + b.open_maintenance*4)
        - LEAST(20, b.low_ratings*10)
        - LEAST(15, b.unread_tenant_messages*5)
        - LEAST(10, b.unacknowledged_notices*3)
        - CASE WHEN b.overdue_balance>0 THEN LEAST(20, 10 + b.overdue_count*3) ELSE 0 END
      ))::integer AS service_quality_score,
      CASE
        WHEN b.aged_maintenance>0 OR b.open_maintenance>0 THEN 'maintenance'
        WHEN b.low_ratings>0 THEN 'service_rating'
        WHEN b.unread_tenant_messages>0 THEN 'communication'
        WHEN b.overdue_balance>0 THEN 'payment_friction'
        WHEN b.unacknowledged_notices>0 THEN 'notice_follow_up'
        ELSE 'healthy'
      END AS primary_driver
    FROM tenant_base b
  ), enriched AS (
    SELECT s.*,
      CASE WHEN service_quality_score < 50 THEN 'poor' WHEN service_quality_score < 75 THEN 'watch' ELSE 'healthy' END AS service_level,
      CASE
        WHEN aged_maintenance>0 THEN 'Resolve aged maintenance and confirm completion with tenant'
        WHEN low_ratings>0 THEN 'Review low-rated service requests and follow up with tenant'
        WHEN unread_tenant_messages>0 THEN 'Clear unanswered tenant messages and close communication loop'
        WHEN overdue_balance>0 THEN 'Review payment friction separately from service quality'
        WHEN unacknowledged_notices>0 THEN 'Confirm notice delivery, acknowledgement or response'
        ELSE 'No immediate service-quality action flagged'
      END AS recommended_action
    FROM scored s
  )
  SELECT jsonb_build_object(
    'summary', jsonb_build_object(
      'active_tenants', count(*),
      'poor_experience', count(*) FILTER (WHERE service_level='poor'),
      'watch_experience', count(*) FILTER (WHERE service_level='watch'),
      'healthy_experience', count(*) FILTER (WHERE service_level='healthy'),
      'open_maintenance_tenants', count(*) FILTER (WHERE open_maintenance>0),
      'aged_maintenance_tenants', count(*) FILTER (WHERE aged_maintenance>0),
      'low_rating_tenants', count(*) FILTER (WHERE low_ratings>0),
      'unread_communication_tenants', count(*) FILTER (WHERE unread_tenant_messages>0),
      'overdue_tenants', count(*) FILTER (WHERE overdue_balance>0),
      'avg_resolution_days', COALESCE(round(avg(avg_resolution_days) FILTER (WHERE avg_resolution_days>0),1),0),
      'avg_tenant_rating', COALESCE(round(avg(tenant_rating_avg) FILTER (WHERE tenant_rating_avg>0),2),0)
    ),
    'tenants', COALESCE((SELECT jsonb_agg(to_jsonb(e) ORDER BY e.service_quality_score ASC, e.aged_maintenance DESC, e.tenant_name ASC) FROM enriched e), '[]'::jsonb),
    'actions', COALESCE((SELECT jsonb_agg(jsonb_build_object(
      'priority',CASE WHEN service_level='poor' THEN 'high' ELSE 'medium' END,
      'tenant_id',tenant_id,'tenant_name',tenant_name,'property_name',property_name,'unit_name',unit_name,
      'title',recommended_action,'score',service_quality_score,'driver',primary_driver
    ) ORDER BY service_quality_score ASC) FROM enriched e WHERE service_level IN ('poor','watch')), '[]'::jsonb)
  ) INTO v_result
  FROM enriched;

  RETURN COALESCE(v_result, jsonb_build_object(
    'summary',jsonb_build_object('active_tenants',0,'poor_experience',0,'watch_experience',0,'healthy_experience',0,'open_maintenance_tenants',0,'aged_maintenance_tenants',0,'low_rating_tenants',0,'unread_communication_tenants',0,'overdue_tenants',0,'avg_resolution_days',0,'avg_tenant_rating',0),
    'tenants','[]'::jsonb,'actions','[]'::jsonb
  ));
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_tenant_retention_intelligence(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id, v_uid);
  v_allowed boolean;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL OR auth.role() <> 'authenticated' THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN
    RAISE EXCEPTION 'Tenant retention scope unauthorized' USING ERRCODE='42501';
  END IF;

  WITH tenant_base AS (
    SELECT t.id tenant_id, t.name tenant_name, t.email, t.phone, t.property_id, t.unit_id,
      COALESCE(t.property,'') property_name, COALESCE(t.unit,'') unit_name,
      l.id lease_id, l.end_date, l.monthly_rent,
      COALESCE((SELECT sum(COALESCE(i.balance_due,0)) FROM public.invoices i
        WHERE i.tenant_id=t.id AND i.manager_id=v_manager AND i.status='overdue' AND COALESCE(i.balance_due,0)>0),0) overdue_balance,
      COALESCE((SELECT count(*) FROM public.invoices i
        WHERE i.tenant_id=t.id AND i.manager_id=v_manager AND i.status='overdue' AND COALESCE(i.balance_due,0)>0),0)::integer overdue_count,
      COALESCE((SELECT count(*) FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_name=t.name))
          AND m.requested_date >= current_date-90),0)::integer maintenance_90d,
      COALESCE((SELECT count(*) FROM public.maintenance_requests m
        WHERE m.manager_id=v_manager AND (m.unit_id=t.unit_id OR (t.unit_id IS NULL AND m.tenant_name=t.name))
          AND m.status IN ('open','pending','in_progress')),0)::integer open_maintenance,
      COALESCE((SELECT count(*) FROM public.lease_renewal_cases c
        WHERE c.tenant_id=t.id AND c.manager_id=v_manager AND c.status IN ('declined','notice_to_vacate')),0)::integer negative_renewal_signals,
      COALESCE((SELECT count(*) FROM public.lease_renewal_cases c
        WHERE c.tenant_id=t.id AND c.manager_id=v_manager AND c.status IN ('sent','negotiating')
          AND c.tenant_decision IS NULL),0)::integer renewal_pending,
      COALESCE((SELECT count(*) FROM public.lease_renewal_cases c
        WHERE c.tenant_id=t.id AND c.manager_id=v_manager AND c.status='accepted'),0)::integer accepted_renewals
    FROM public.tenants t
    LEFT JOIN LATERAL (
      SELECT l1.* FROM public.leases l1
      WHERE l1.tenant_id=t.id AND l1.manager_id=v_manager AND l1.status IN ('active','expiring')
      ORDER BY l1.end_date DESC LIMIT 1
    ) l ON true
    WHERE t.manager_id=v_manager AND t.status='active'
  ), scored AS (
    SELECT b.*,
      LEAST(100, GREATEST(0,
        LEAST(35, CASE WHEN b.overdue_balance>0 THEN 15 + LEAST(20,b.overdue_count*5) ELSE 0 END)
        + LEAST(25, b.maintenance_90d*5 + b.open_maintenance*5)
        + LEAST(30, b.negative_renewal_signals*20 + CASE WHEN b.end_date BETWEEN current_date AND current_date+90 AND b.renewal_pending>0 THEN 10 ELSE 0 END)
        + CASE WHEN b.end_date BETWEEN current_date AND current_date+30 THEN 10 ELSE 0 END
      ))::integer churn_risk_score,
      CASE
        WHEN b.negative_renewal_signals>0 THEN 'renewal_decision'
        WHEN b.overdue_balance>0 THEN 'payment_stress'
        WHEN b.open_maintenance>0 OR b.maintenance_90d>=2 THEN 'service_experience'
        WHEN b.end_date BETWEEN current_date AND current_date+30 THEN 'renewal_window'
        ELSE 'stable'
      END primary_driver
    FROM tenant_base b
  ), enriched AS (
    SELECT s.*, CASE WHEN churn_risk_score>=70 THEN 'high' WHEN churn_risk_score>=40 THEN 'medium' ELSE 'low' END risk_level,
      CASE
        WHEN negative_renewal_signals>0 THEN 'Contact tenant and resolve renewal/exit decision'
        WHEN overdue_balance>0 THEN 'Review arrears and recovery position'
        WHEN open_maintenance>0 OR maintenance_90d>=2 THEN 'Review recent service issues and close outstanding maintenance'
        WHEN end_date BETWEEN current_date AND current_date+30 THEN 'Prioritize renewal conversation'
        ELSE 'No immediate retention action flagged'
      END recommended_action
    FROM scored s
  )
  SELECT jsonb_build_object(
    'summary', jsonb_build_object(
      'active_tenants', count(*),
      'high_risk', count(*) FILTER (WHERE risk_level='high'),
      'medium_risk', count(*) FILTER (WHERE risk_level='medium'),
      'low_risk', count(*) FILTER (WHERE risk_level='low'),
      'overdue_tenants', count(*) FILTER (WHERE overdue_balance>0),
      'service_issue_tenants', count(*) FILTER (WHERE open_maintenance>0 OR maintenance_90d>=2),
      'renewal_decision_tenants', count(*) FILTER (WHERE negative_renewal_signals>0 OR renewal_pending>0)
    ),
    'tenants', COALESCE((SELECT jsonb_agg(to_jsonb(e) ORDER BY e.churn_risk_score DESC, e.end_date ASC NULLS LAST, e.tenant_name ASC) FROM enriched e), '[]'::jsonb),
    'actions', COALESCE((SELECT jsonb_agg(jsonb_build_object('priority',CASE WHEN risk_level='high' THEN 'high' ELSE 'medium' END,'tenant_id',tenant_id,'tenant_name',tenant_name,'property_name',property_name,'unit_name',unit_name,'title',recommended_action,'score',churn_risk_score) ORDER BY churn_risk_score DESC) FROM enriched e WHERE churn_risk_score>=40), '[]'::jsonb)
  ) INTO v_result
  FROM enriched;
  RETURN COALESCE(v_result, jsonb_build_object('summary',jsonb_build_object('active_tenants',0,'high_risk',0,'medium_risk',0,'low_risk',0,'overdue_tenants',0,'service_issue_tenants',0,'renewal_decision_tenants',0),'tenants','[]'::jsonb,'actions','[]'::jsonb));
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_tenant_service_recovery_dashboard(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid := COALESCE(p_manager_id,v_uid);
  v_allowed boolean;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL OR auth.role()<>'authenticated' THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN
    RAISE EXCEPTION 'Tenant service recovery scope unauthorized' USING ERRCODE='42501';
  END IF;

  WITH c AS (
    SELECT r.*, t.name tenant_name, COALESCE(t.property,'') property_name, COALESCE(t.unit,'') unit_name,
      COALESCE((SELECT count(*) FROM public.tenant_service_recovery_communications rc WHERE rc.case_id=r.id AND rc.status='queued'),0)::integer queued_communications,
      COALESCE((SELECT count(*) FROM public.tenant_service_recovery_communications rc WHERE rc.case_id=r.id AND rc.status='sent'),0)::integer sent_communications
    FROM public.tenant_service_recovery_cases r
    JOIN public.tenants t ON t.id=r.tenant_id
    WHERE r.manager_id=v_manager
  )
  SELECT jsonb_build_object(
    'summary',jsonb_build_object(
      'open_cases',count(*) FILTER (WHERE status IN ('open','contacted','in_progress')),
      'critical_cases',count(*) FILTER (WHERE priority='critical' AND status NOT IN ('resolved','closed','cancelled')),
      'high_cases',count(*) FILTER (WHERE priority='high' AND status NOT IN ('resolved','closed','cancelled')),
      'awaiting_contact',count(*) FILTER (WHERE status='open'),
      'in_progress',count(*) FILTER (WHERE status='in_progress'),
      'resolved_30d',count(*) FILTER (WHERE status IN ('resolved','closed') AND COALESCE(resolved_at,closed_at)>=now()-interval '30 days'),
      'queued_followups',COALESCE(sum(queued_communications),0)
    ),
    'cases',COALESCE((SELECT jsonb_agg(to_jsonb(c) ORDER BY CASE c.priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'normal' THEN 2 ELSE 3 END,c.opened_at ASC) FROM c),'[]'::jsonb)
  ) INTO v_result FROM c;
  RETURN COALESCE(v_result,jsonb_build_object('summary',jsonb_build_object(),'cases','[]'::jsonb));
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_manager_unit_payment_reconciliation(p_as_of date DEFAULT CURRENT_DATE)
 RETURNS TABLE(property_id uuid, property_name text, unit_id uuid, unit_number text, unit_status text, monthly_rent numeric, invoiced_amount numeric, paid_amount numeric, balance_due numeric, overdue_amount numeric, invoice_count bigint, open_invoice_count bigint, payment_count bigint, payer_count bigint, last_payment_at timestamp with time zone, payment_status text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT p.id,p.name,r.*
  FROM public.properties p
  JOIN LATERAL public.get_unit_payment_reconciliation(p.id,p_as_of) r ON true
  WHERE p.manager_id=auth.uid()
     OR public.submanager_allows(p.manager_id, auth.uid(), 'can_view_invoices')
  ORDER BY p.name,r.unit_number;
$function$;

CREATE OR REPLACE FUNCTION public.get_operation_work_queue(p_manager_id uuid DEFAULT auth.uid(), p_status text DEFAULT 'active'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_maintenance') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Operation work queue scope unauthorized' USING ERRCODE='42501'; END IF;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',w.id,'source_type',w.source_type,'source_id',w.source_id,'title',w.title,'description',w.description,'href',w.href,'priority',w.priority,'status',w.status,'assigned_to',w.assigned_to,'assignee_id',w.assigned_to,'assignee_name',COALESCE(p.full_name,''),'due_at',w.due_at,'sla_due_at',w.sla_due_at,'created_at',w.created_at,'updated_at',w.updated_at) ORDER BY CASE w.priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'normal' THEN 2 ELSE 3 END,w.due_at NULLS LAST,w.created_at DESC),'[]'::jsonb)
  INTO v_result
  FROM public.operation_work_items w LEFT JOIN public.profiles p ON p.id=w.assigned_to
  WHERE w.manager_id=v_manager AND (p_status='all' OR (p_status='active' AND w.status IN ('open','in_progress')) OR w.status=p_status);
  RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_operation_work_queue_metrics(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_result jsonb;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_maintenance') INTO v_ok;
 IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Work queue scope unauthorized' USING ERRCODE='42501'; END IF;
 SELECT jsonb_build_object(
  'active',count(*) FILTER(WHERE status IN('open','in_progress')),
  'unassigned',count(*) FILTER(WHERE status IN('open','in_progress') AND assigned_to IS NULL),
  'due_today',count(*) FILTER(WHERE status IN('open','in_progress') AND sla_due_at IS NOT NULL AND sla_due_at<=date_trunc('day',now())+interval '1 day'),
  'sla_breached',count(*) FILTER(WHERE status IN('open','in_progress') AND sla_due_at IS NOT NULL AND sla_due_at<now()),
  'critical',count(*) FILTER(WHERE status IN('open','in_progress') AND priority='critical'),
  'escalated',count(*) FILTER(WHERE status IN('open','in_progress') AND escalation_level>0)
 ) INTO v_result FROM public.operation_work_items WHERE manager_id=v_manager;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_operation_work_team(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_result jsonb;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_maintenance') INTO v_ok;
 IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Work queue scope unauthorized' USING ERRCODE='42501'; END IF;
 SELECT jsonb_build_object(
  'members',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',x.id,'name',COALESCE(p.full_name,p.email),'role',x.role,'active',true) ORDER BY x.name) FROM (
    SELECT v_manager id, 'manager' role, COALESCE(p.full_name,p.email,'Manager') name FROM public.profiles p WHERE p.id=v_manager
    UNION ALL
    SELECT ms.submanager_user_id id, 'submanager' role, COALESCE(p.full_name,p.email,'Submanager') name FROM public.manager_submanagers ms LEFT JOIN public.profiles p ON p.id=ms.submanager_user_id WHERE ms.manager_id=v_manager
  ) x LEFT JOIN public.profiles p ON p.id=x.id),'[]'::jsonb),
  'workload',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',x.id,'name',x.name,'role',x.role,'active',true,'active_count',x.active_count,'unassigned_count',x.unassigned_count,'breached_count',x.breached_count,'completed_30d',x.completed_30d,'completion_rate',CASE WHEN x.completed_30d+x.active_count=0 THEN 100 ELSE ROUND((x.completed_30d::numeric*100)/NULLIF(x.completed_30d+x.active_count,0),1) END) ORDER BY x.active_count DESC,x.name) FROM (
    SELECT m.id,m.name,m.role,
      count(w.id) FILTER(WHERE w.status IN('open','in_progress')) active_count,
      count(w.id) FILTER(WHERE w.status IN('open','in_progress') AND w.assigned_to IS NULL) unassigned_count,
      count(w.id) FILTER(WHERE w.status IN('open','in_progress') AND w.sla_due_at<now()) breached_count,
      count(w.id) FILTER(WHERE w.status='completed' AND w.completed_at>=now()-interval '30 days') completed_30d
    FROM (
      SELECT v_manager id,'manager' role,COALESCE(p.full_name,p.email,'Manager') name FROM public.profiles p WHERE p.id=v_manager
      UNION ALL
      SELECT ms.submanager_user_id id,'submanager' role,COALESCE(p.full_name,p.email,'Submanager') name FROM public.manager_submanagers ms LEFT JOIN public.profiles p ON p.id=ms.submanager_user_id WHERE ms.manager_id=v_manager
    ) m LEFT JOIN public.operation_work_items w ON w.manager_id=v_manager AND w.assigned_to=m.id GROUP BY m.id,m.name,m.role
  ) x),'[]'::jsonb)
 ) INTO v_result;
 RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_payer_share_status(p_tenant_id uuid, p_payer_id uuid)
 RETURNS TABLE(invoice_id uuid, invoice_number text, balance_due numeric, share numeric, paid_by_payer numeric, remaining numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_mgr uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE = '28000'; END IF;
  SELECT manager_id INTO v_mgr FROM public.tenants WHERE id = p_tenant_id;
  IF v_mgr IS NULL OR NOT (
       v_mgr = v_uid
       OR public.submanager_allows(v_mgr, v_uid, 'can_view_invoices')
     ) THEN
    RAISE EXCEPTION 'Tenant is outside your managed portfolio' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payment_payers WHERE id = p_payer_id AND tenant_id = p_tenant_id) THEN
    RAISE EXCEPTION 'Payer is not registered for this tenant' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT i.id, i.invoice_number, GREATEST(COALESCE(i.balance_due, i.amount), 0),
         public.payer_invoice_share(p_payer_id, i.id),
         public.payer_invoice_paid(p_payer_id, i.id),
         CASE WHEN public.payer_invoice_share(p_payer_id, i.id) IS NULL THEN NULL
              ELSE GREATEST(public.payer_invoice_share(p_payer_id, i.id) - public.payer_invoice_paid(p_payer_id, i.id), 0) END
  FROM public.invoices i
  WHERE i.tenant_id = p_tenant_id AND i.status IN ('pending', 'overdue', 'partially_paid')
  ORDER BY i.due_date ASC NULLS LAST;
END $function$;

CREATE OR REPLACE FUNCTION public.get_payment_exception_control_center(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_scope_ok boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_scope_ok;
  IF NOT COALESCE(v_scope_ok,false) THEN RAISE EXCEPTION 'Payment exception scope unauthorized' USING ERRCODE='42501'; END IF;

  RETURN jsonb_build_object(
    'stale_pending', COALESCE((SELECT jsonb_agg(x.row ORDER BY x.created_at DESC) FROM (SELECT jsonb_build_object('id',pt.id,'amount',pt.amount,'status',pt.status,'created_at',pt.created_at,'updated_at',pt.updated_at,'reference',COALESCE(pt.mpesa_receipt_number,pt.bank_reference,pt.checkout_request_id::text)) AS row, pt.created_at FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status IN ('pending','initiating') AND COALESCE(pt.initiated_at,pt.created_at) < now()-interval '60 minutes' ORDER BY pt.created_at DESC LIMIT 50) x),'[]'::jsonb),
    'allocation_mismatches', COALESCE((SELECT jsonb_agg(x.row ORDER BY x.created_at DESC) FROM (SELECT jsonb_build_object('id',pt.id,'amount',pt.amount,'allocated_amount',COALESCE(a.allocated_amount,0),'difference',ROUND((pt.amount-COALESCE(a.allocated_amount,0))::numeric,2),'created_at',pt.created_at,'reference',COALESCE(pt.mpesa_receipt_number,pt.bank_reference,pt.checkout_request_id::text)) AS row, pt.created_at FROM public.payment_transactions pt LEFT JOIN LATERAL (SELECT SUM(pa.allocated_amount) allocated_amount FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id) a ON true WHERE pt.manager_id=v_manager AND pt.status='completed' AND ABS(pt.amount-COALESCE(a.allocated_amount,0)) > 0.01 ORDER BY pt.created_at DESC LIMIT 50) x),'[]'::jsonb),
    'receipt_recovery', COALESCE((SELECT jsonb_agg(x.row ORDER BY x.created_at DESC) FROM (SELECT jsonb_build_object('id',pt.id,'amount',pt.amount,'status',pt.status,'created_at',pt.created_at,'reference',COALESCE(pt.mpesa_receipt_number,pt.bank_reference,pt.checkout_request_id::text)) AS row, pt.created_at FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status='completed' AND NOT EXISTS (SELECT 1 FROM public.issued_payment_receipts r WHERE r.transaction_id=pt.id) ORDER BY pt.created_at DESC LIMIT 50) x),'[]'::jsonb),
    'failed_24h', COALESCE((SELECT jsonb_agg(x.row ORDER BY x.updated_at DESC) FROM (SELECT jsonb_build_object('id',pt.id,'amount',pt.amount,'updated_at',pt.updated_at,'reference',COALESCE(pt.mpesa_receipt_number,pt.bank_reference,pt.checkout_request_id::text)) AS row, pt.updated_at FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status='failed' AND COALESCE(pt.updated_at,pt.created_at) >= now()-interval '24 hours' ORDER BY pt.updated_at DESC LIMIT 50) x),'[]'::jsonb)
  );
END $function$;

CREATE OR REPLACE FUNCTION public.get_payment_reconciliation_summary(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_scope uuid[]; v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF v_uid<>v_manager AND NOT public.submanager_allows(v_manager, v_uid, 'can_view_invoices') THEN
    RAISE EXCEPTION 'Reconciliation scope unauthorized' USING ERRCODE='42501';
  END IF;
  SELECT jsonb_build_object(
    'pending_count', (SELECT COUNT(*) FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status IN ('pending','initiating')),
    'stale_pending_count', (SELECT COUNT(*) FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status IN ('pending','initiating') AND COALESCE(pt.initiated_at,pt.created_at) < now()-interval '60 minutes'),
    'failed_count_24h', (SELECT COUNT(*) FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status='failed' AND COALESCE(pt.updated_at,pt.created_at) >= now()-interval '24 hours'),
    'allocation_mismatch_count', (SELECT COUNT(*) FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status='completed' AND ABS(pt.amount-COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id),0)) > 0.01),
    'issued_receipt_count', (SELECT COUNT(*) FROM public.issued_payment_receipts r JOIN public.payment_transactions pt ON pt.id=r.transaction_id WHERE pt.manager_id=v_manager),
    'issued_receipt_total', (SELECT COALESCE(SUM(r.total_amount),0) FROM public.issued_payment_receipts r JOIN public.payment_transactions pt ON pt.id=r.transaction_id WHERE pt.manager_id=v_manager)
  ) INTO v_result;
  RETURN v_result;
END $function$;

CREATE OR REPLACE FUNCTION public.get_properties_with_tenant_counts(p_manager_id uuid)
 RETURNS TABLE(id uuid, name text, address text, units integer, occupied_units integer, revenue numeric, image_url text, tenant_count bigint, active_tenant_count bigint, occupancy_rate numeric, status text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  -- Security validation
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid() 
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_properties')
       AND NOT EXISTS (
         SELECT 1 FROM public.user_roles 
         WHERE user_id = auth.uid() AND role IN ('webhost', 'platform_admin')
       ) THEN
      RAISE EXCEPTION 'Unauthorized: Manager ID mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN QUERY
  SELECT 
    pr.id,
    pr.name,
    pr.address,
    pr.units,
    pr.occupied_units,
    pr.revenue,
    pr.image_url,
    COUNT(t.id) as tenant_count,
    COUNT(t.id) FILTER (WHERE t.status = 'active') as active_tenant_count,
    CASE WHEN pr.units > 0 THEN ROUND((pr.occupied_units::NUMERIC / pr.units) * 100, 1) ELSE 0 END as occupancy_rate,
    pr.status
  FROM properties pr
  LEFT JOIN tenants t ON t.property_id = pr.id
  WHERE pr.manager_id = p_manager_id AND pr.status != 'inactive'
  GROUP BY pr.id, pr.name, pr.address, pr.units, pr.occupied_units, pr.revenue, pr.image_url, pr.status
  ORDER BY pr.created_at DESC;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_tenant_financial_position(p_tenant_id uuid)
 RETURNS TABLE(tenant_id uuid, total_invoiced numeric, total_paid numeric, total_credited numeric, outstanding numeric, overdue numeric, invoice_count bigint, open_invoice_count bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_manager uuid;
BEGIN
  SELECT t.manager_id INTO v_manager FROM public.tenants t WHERE t.id=p_tenant_id;
  IF v_manager IS NULL THEN RAISE EXCEPTION 'Tenant not found' USING ERRCODE='P0002'; END IF;
  IF auth.role() <> 'service_role' AND NOT (
    v_uid = p_tenant_id OR v_uid = v_manager OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices')
  ) THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;

  RETURN QUERY
  WITH inv AS (
    SELECT COALESCE(SUM(COALESCE(i.original_amount,i.amount)),0) total,
           COALESCE(SUM(COALESCE(i.balance_due,0)) FILTER(WHERE i.status IN ('pending','partially_paid','overdue')),0) open,
           COALESCE(SUM(COALESCE(i.balance_due,0)) FILTER(WHERE i.status='overdue'),0) late,
           COUNT(*) cnt,
           COUNT(*) FILTER(WHERE i.status IN ('pending','partially_paid','overdue')) open_cnt
    FROM public.invoices i WHERE i.tenant_id=p_tenant_id AND i.status <> 'cancelled'
  ),
  pay AS (
    SELECT COALESCE(SUM(pa.allocated_amount),0) paid
    FROM public.payment_allocations pa
    JOIN public.payment_transactions pt ON pt.id=pa.transaction_id
    WHERE pa.tenant_id=p_tenant_id AND pt.status='completed'
  ),
  cred AS (
    SELECT COALESCE(SUM(CASE WHEN entry_type='credit' THEN amount ELSE -amount END),0) credited
    FROM public.tenant_credit_ledger WHERE tenant_id=p_tenant_id
  )
  SELECT p_tenant_id, inv.total, pay.paid, GREATEST(cred.credited,0), GREATEST(inv.open,0), GREATEST(inv.late,0), inv.cnt, inv.open_cnt
  FROM inv,pay,cred;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_tenants_with_properties(p_manager_id uuid)
 RETURNS TABLE(id uuid, name text, email text, phone text, status text, property_name text, property_id uuid, unit_id uuid, unit_label text, monthly_rent numeric, move_in_date date, created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  -- Security validation: Caller must be authenticated or service_role
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    -- Webhosts are strictly denied access to tenant PII per Role Architecture Firewall
    IF p_manager_id != auth.uid() 
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_tenants') THEN
      RAISE EXCEPTION 'Unauthorized: Cannot access tenant data for manager %', p_manager_id USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN QUERY
  SELECT 
    t.id,
    t.name,
    t.email,
    t.phone,
    t.status,
    p.name as property_name,
    t.property_id,
    t.unit_id,
    pu.label as unit_label,
    t.monthly_rent,
    t.move_in_date,
    t.created_at
  FROM tenants t
  LEFT JOIN properties p ON p.id = t.property_id
  LEFT JOIN property_units pu ON pu.id = t.unit_id
  WHERE t.manager_id = p_manager_id
  ORDER BY t.name;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_unit_billing_summary(p_property_id uuid)
 RETURNS TABLE(unit_id uuid, unit_number text, tenant_count bigint, invoice_count bigint, invoiced_amount numeric, paid_amount numeric, balance_due numeric, paid_units boolean, overdue_amount numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT u.id,u.unit_number,
         count(DISTINCT l.tenant_id),count(i.id),
         round(COALESCE(sum(i.amount),0),2),round(COALESCE(sum(i.paid_amount),0),2),round(COALESCE(sum(i.balance_due),0),2),
         COALESCE(sum(CASE WHEN i.status='paid' THEN 1 ELSE 0 END),0)>0,
         round(COALESCE(sum(CASE WHEN i.status='overdue' THEN i.balance_due ELSE 0 END),0),2)
  FROM public.units u
  LEFT JOIN public.leases l ON l.unit_id=u.id
  LEFT JOIN public.invoices i ON i.lease_id=l.id
  WHERE u.property_id=p_property_id
    AND EXISTS (SELECT 1 FROM public.properties p WHERE p.id=u.property_id AND (p.manager_id=auth.uid() OR public.submanager_allows(p.manager_id, auth.uid(), 'can_view_invoices') OR EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=p.id AND pl.landlord_user_id=auth.uid())))
  GROUP BY u.id,u.unit_number
  ORDER BY u.unit_number;
$function$;

CREATE OR REPLACE FUNCTION public.get_unit_payment_activity(p_unit_id uuid, p_as_of date DEFAULT CURRENT_DATE)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  WITH scope AS (
    SELECT u.id,u.property_id,p.manager_id
    FROM public.units u JOIN public.properties p ON p.id=u.property_id
    WHERE u.id=p_unit_id
      AND (p.manager_id=auth.uid()
        OR public.submanager_allows(p.manager_id, auth.uid(), 'can_view_invoices')
        OR EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=p.id AND pl.landlord_user_id=auth.uid()))
  ),
  allocations AS (
    SELECT
      pa.id AS allocation_id,
      pa.transaction_id,
      pa.invoice_id,
      pa.allocated_amount,
      pt.amount AS transaction_amount,
      pt.payment_method,
      pt.payment_type,
      pt.status AS transaction_status,
      pt.bank_reference,
      pt.mpesa_receipt_number,
      pt.completed_at,
      pt.created_at,
      COALESCE(pp.display_name,'Unattributed payer') AS payer_name,
      pp.party_type AS payer_type,
      i.invoice_number,
      i.due_date,
      i.status AS invoice_status,
      public.resolve_tenant_auth_user(i.tenant_id) AS tenant_auth_user_id
    FROM public.payment_allocations pa
    JOIN public.payment_transactions pt ON pt.id=pa.transaction_id
    JOIN public.invoices i ON i.id=pa.invoice_id
    JOIN scope s ON s.id=COALESCE(pa.unit_id,i.unit_id)
    LEFT JOIN public.payment_parties pp ON pp.id=pa.payer_party_id
    WHERE COALESCE(pa.unit_id,i.unit_id)=p_unit_id
      AND COALESCE(pt.completed_at,pt.created_at)::date <= p_as_of
    ORDER BY COALESCE(pt.completed_at,pt.created_at) DESC,pa.created_at DESC
  ),
  authorized AS (SELECT EXISTS(SELECT 1 FROM scope) AS ok),
  can_see_tenant AS (
    SELECT EXISTS(
      SELECT 1 FROM scope s WHERE s.manager_id=auth.uid()
        OR public.submanager_allows(s.manager_id, auth.uid(), 'can_view_invoices')
    ) AS allowed
  )
  SELECT jsonb_build_object(
    'unit', COALESCE((SELECT to_jsonb(u) FROM public.units u JOIN scope s ON s.id=u.id), '{}'::jsonb),
    'property', COALESCE((SELECT to_jsonb(p) FROM public.properties p JOIN scope s ON s.id=p.id), '{}'::jsonb),
    'allocations', COALESCE((SELECT jsonb_agg(
      CASE WHEN (SELECT allowed FROM can_see_tenant) THEN
        jsonb_build_object('allocation_id',a.allocation_id,'transaction_id',a.transaction_id,'invoice_id',a.invoice_id,'allocated_amount',a.allocated_amount,'transaction_amount',a.transaction_amount,'payment_method',a.payment_method,'payment_type',a.payment_type,'transaction_status',a.transaction_status,'bank_reference',a.bank_reference,'mpesa_receipt_number',a.mpesa_receipt_number,'completed_at',a.completed_at,'created_at',a.created_at,'payer_name',a.payer_name,'payer_type',a.payer_type,'invoice_number',a.invoice_number,'due_date',a.due_date,'invoice_status',a.invoice_status,'tenant_auth_user_id',a.tenant_auth_user_id)
      ELSE
        jsonb_build_object('allocation_id',a.allocation_id,'transaction_id',a.transaction_id,'invoice_id',a.invoice_id,'allocated_amount',a.allocated_amount,'transaction_amount',a.transaction_amount,'payment_method',a.payment_method,'payment_type',a.payment_type,'transaction_status',a.transaction_status,'bank_reference',a.bank_reference,'mpesa_receipt_number',a.mpesa_receipt_number,'completed_at',a.completed_at,'created_at',a.created_at,'payer_name',a.payer_name,'payer_type',a.payer_type,'invoice_number',a.invoice_number,'due_date',a.due_date,'invoice_status',a.invoice_status)
      END ORDER BY a.completed_at DESC NULLS LAST,a.created_at DESC
    ) FROM allocations a),'[]'::jsonb),
    'authorized',(SELECT ok FROM authorized)
  );
$function$;

CREATE OR REPLACE FUNCTION public.get_unit_payment_reconciliation(p_property_id uuid, p_as_of date DEFAULT CURRENT_DATE)
 RETURNS TABLE(unit_id uuid, unit_number text, unit_status text, monthly_rent numeric, invoiced_amount numeric, paid_amount numeric, balance_due numeric, overdue_amount numeric, invoice_count bigint, open_invoice_count bigint, payment_count bigint, payer_count bigint, last_payment_at timestamp with time zone, payment_status text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  WITH scope AS (
    SELECT p.id, p.manager_id
    FROM public.properties p
    WHERE p.id=p_property_id
      AND (
        p.manager_id=auth.uid()
        OR public.submanager_allows(p.manager_id, auth.uid(), 'can_view_invoices')
        OR EXISTS (SELECT 1 FROM public.property_landlords pl WHERE pl.property_id=p.id AND pl.landlord_user_id=auth.uid())
      )
  ),
  inv AS (
    SELECT
      i.id,
      COALESCE(i.unit_id,l.unit_id) AS unit_id,
      i.amount,
      COALESCE(i.paid_amount,0) AS paid_amount,
      GREATEST(COALESCE(i.balance_due,i.amount-COALESCE(i.paid_amount,0)),0) AS balance_due,
      i.status,
      i.due_date
    FROM public.invoices i
    LEFT JOIN public.leases l ON l.id=i.lease_id
    JOIN public.units u ON u.id=COALESCE(i.unit_id,l.unit_id)
    JOIN scope s ON s.id=u.property_id
  ),
  alloc AS (
    SELECT
      pa.invoice_id,
      COALESCE(pa.unit_id, inv.unit_id) AS unit_id,
      pa.allocated_amount,
      pt.id AS transaction_id,
      pt.completed_at,
      pa.payer_party_id
    FROM public.payment_allocations pa
    JOIN public.payment_transactions pt ON pt.id=pa.transaction_id AND pt.status='completed'
    JOIN inv ON inv.id=pa.invoice_id
    WHERE COALESCE(pt.completed_at,pt.created_at)::date <= p_as_of
  ),
  inv_totals AS (
    SELECT unit_id,
      COALESCE(SUM(amount),0)::numeric AS invoiced_amount,
      COALESCE(SUM(paid_amount),0)::numeric AS paid_amount,
      COALESCE(SUM(balance_due),0)::numeric AS balance_due,
      COALESCE(SUM(CASE WHEN status='overdue' THEN balance_due ELSE 0 END),0)::numeric AS overdue_amount,
      COUNT(DISTINCT id) AS invoice_count,
      COUNT(DISTINCT id) FILTER (WHERE balance_due>0) AS open_invoice_count
    FROM inv GROUP BY unit_id
  ),
  alloc_totals AS (
    SELECT unit_id, COUNT(DISTINCT transaction_id) AS payment_count,
      COUNT(DISTINCT payer_party_id) FILTER (WHERE payer_party_id IS NOT NULL) AS payer_count,
      MAX(completed_at) AS last_payment_at
    FROM alloc GROUP BY unit_id
  ),
  rows AS (
    SELECT u.id AS unit_id,u.unit_number,u.status AS unit_status,COALESCE(u.monthly_rent,0)::numeric AS monthly_rent,
      COALESCE(it.invoiced_amount,0) AS invoiced_amount,COALESCE(it.paid_amount,0) AS paid_amount,COALESCE(it.balance_due,0) AS balance_due,COALESCE(it.overdue_amount,0) AS overdue_amount,
      COALESCE(it.invoice_count,0) AS invoice_count,COALESCE(it.open_invoice_count,0) AS open_invoice_count,
      COALESCE(at.payment_count,0) AS payment_count,COALESCE(at.payer_count,0) AS payer_count,at.last_payment_at AS last_payment_at
    FROM public.units u
    JOIN scope s ON s.id=u.property_id
    LEFT JOIN inv_totals it ON it.unit_id=u.id
    LEFT JOIN alloc_totals at ON at.unit_id=u.id
  )
  SELECT r.*,
    CASE
      WHEN r.invoice_count=0 THEN 'no_billing'
      WHEN r.balance_due<=0 THEN 'paid'
      WHEN r.paid_amount>0 AND r.balance_due>0 THEN 'partially_paid'
      WHEN r.overdue_amount>0 THEN 'overdue'
      ELSE 'pending'
    END AS payment_status
  FROM rows r
  ORDER BY r.unit_number;
$function$;

CREATE OR REPLACE FUNCTION public.link_landlord_atomic(p_property_id uuid, p_landlord_user_id uuid, p_revenue_share_pct numeric DEFAULT 100)
 RETURNS property_landlords
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.property_landlords%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.properties WHERE id=p_property_id AND (manager_id=auth.uid() OR public.submanager_allows(public.properties.manager_id, auth.uid(), 'MANAGER_ONLY'))) THEN RAISE EXCEPTION 'Property not found or unauthorized' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id=p_landlord_user_id AND role='landlord') THEN RAISE EXCEPTION 'User is not a landlord' USING ERRCODE='22023'; END IF;
  IF p_revenue_share_pct < 0 OR p_revenue_share_pct > 100 THEN RAISE EXCEPTION 'Revenue share must be 0-100' USING ERRCODE='22023'; END IF;
  INSERT INTO public.property_landlords(property_id,landlord_user_id,manager_id,revenue_share_pct)
  VALUES(p_property_id,p_landlord_user_id,(SELECT manager_id FROM public.properties WHERE id=p_property_id),p_revenue_share_pct)
  ON CONFLICT(property_id,landlord_user_id) DO UPDATE
    SET manager_id=EXCLUDED.manager_id, revenue_share_pct=EXCLUDED.revenue_share_pct, updated_at=now()
  RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.link_payer_to_unit_atomic(p_payer_party_id uuid, p_unit_id uuid, p_relationship text DEFAULT NULL::text)
 RETURNS payer_unit_links
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.payer_unit_links%ROWTYPE; v_property uuid; v_manager uuid;
BEGIN
  SELECT property_id INTO v_property FROM public.units WHERE id=p_unit_id;
  SELECT manager_id INTO v_manager FROM public.properties WHERE id=v_property;
  IF v_property IS NULL OR v_manager IS NULL THEN RAISE EXCEPTION 'Unit not found' USING ERRCODE='P0002'; END IF;
  IF auth.uid()<>v_manager AND NOT public.submanager_allows(v_manager, auth.uid(), 'can_record_payments') AND NOT EXISTS (SELECT 1 FROM public.payment_parties pp WHERE pp.id=p_payer_party_id AND pp.user_id=auth.uid()) THEN
    RAISE EXCEPTION 'Unit payer link unauthorized' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.payer_unit_links(payer_party_id,unit_id,property_id,tenant_id,relationship)
  VALUES(p_payer_party_id,p_unit_id,v_property,(SELECT tenant_id FROM public.leases WHERE unit_id=p_unit_id AND status IN ('active','Active') ORDER BY start_date DESC LIMIT 1),p_relationship)
  ON CONFLICT(payer_party_id,unit_id) DO UPDATE SET is_active=true,relationship=EXCLUDED.relationship,tenant_id=EXCLUDED.tenant_id,property_id=EXCLUDED.property_id
  RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.link_physical_receipt_payment_atomic(p_receipt_id uuid, p_invoice_id uuid DEFAULT NULL::uuid, p_reference text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE r public.physical_receipts%ROWTYPE; t public.tenants%ROWTYPE; pay jsonb;
BEGIN
  IF auth.role() <> 'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT * INTO r FROM public.physical_receipts WHERE id=p_receipt_id FOR UPDATE;
  IF r.id IS NULL THEN RAISE EXCEPTION 'Physical receipt not found' USING ERRCODE='P0002'; END IF;
  SELECT * INTO t FROM public.tenants WHERE id=r.tenant_id FOR UPDATE;
  IF t.id IS NULL OR NOT (r.manager_id=auth.uid() OR public.submanager_allows(r.manager_id, auth.uid(), 'can_record_payments')) THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;
  IF r.linked_transaction_id IS NOT NULL THEN RETURN jsonb_build_object('success',true,'idempotent',true,'transaction_id',r.linked_transaction_id); END IF;
  pay := public.process_payment_atomic(r.tenant_id,r.manager_id,r.amount,r.payment_method,r.receipt_date,COALESCE(NULLIF(p_reference,''),NULLIF(r.reference,''),r.receipt_number),p_invoice_id,NULL,r.unit_id,r.property_id,NULL,NULL,auth.uid(),'Physical receipt verification',NULL);
  UPDATE public.physical_receipts SET linked_transaction_id=(pay->>'transaction_id')::uuid,linked_invoice_id=p_invoice_id WHERE id=r.id;
  RETURN pay || jsonb_build_object('success',true,'receipt_id',r.id);
END; $function$;

CREATE OR REPLACE FUNCTION public.lock_invoices_for_update(p_invoice_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    -- Verify that all requested invoices belong to caller's tenant or manager scope
    IF EXISTS (
      SELECT 1 FROM public.invoices i
      LEFT JOIN public.tenants t ON i.tenant_id = t.id
      WHERE i.id = ANY(p_invoice_ids)
        AND t.manager_id != auth.uid()
        AND NOT public.submanager_allows(t.manager_id, auth.uid(), 'can_create_invoices')
        AND NOT EXISTS (
          SELECT 1 FROM public.user_roles 
          WHERE user_id = auth.uid() AND tenant_id = t.id
        )
    ) THEN
      RAISE EXCEPTION 'Unauthorized: Contains invoices outside caller scope' USING ERRCODE = '42501';
    END IF;
  END IF;

  PERFORM id FROM public.invoices
  WHERE id = ANY(p_invoice_ids)
  FOR UPDATE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.mark_missed_collection_promises_atomic(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=coalesce(p_manager_id,v_uid); v_ok boolean; v_marked integer:=0; r record;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_record_payments') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Promise monitoring scope unauthorized' USING ERRCODE='42501'; END IF;
  FOR r IN SELECT c.id,c.invoice_id FROM public.collection_recovery_cases c JOIN public.invoices i ON i.id=c.invoice_id WHERE c.manager_id=v_manager AND c.stage='promise_to_pay' AND c.promise_due_date<current_date AND greatest(0,coalesce(i.balance_due,0))>0 LOOP
    UPDATE public.collection_recovery_cases SET stage='escalated',next_action_at=now(),notes=trim(both E'\n' from concat_ws(E'\n',nullif(notes,''),'Promise-to-pay missed; automatically escalated for recovery follow-up.')),updated_at=now() WHERE id=r.id AND stage='promise_to_pay';
    IF FOUND THEN v_marked:=v_marked+1; END IF;
    INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,due_at)
    SELECT v_manager,'collection_promise_missed',r.id,'Follow up missed payment promise','A recorded promise-to-pay has passed without the invoice being cleared.','/billing','high',now()
    WHERE NOT EXISTS (SELECT 1 FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.source_type='collection_promise_missed' AND w.source_id=r.id AND w.status NOT IN ('completed','cancelled'));
  END LOOP;
  RETURN jsonb_build_object('escalated',v_marked);
END $function$;

CREATE OR REPLACE FUNCTION public.mark_physical_document_sent_atomic(p_document_id uuid, p_document_type text, p_sent_via text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_manager uuid; v_rows integer;
BEGIN
  IF auth.role() <> 'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_document_type='receipt' THEN
    SELECT manager_id INTO v_manager FROM public.physical_receipts WHERE id=p_document_id FOR UPDATE;
    IF v_manager IS NULL OR v_manager<>auth.uid() AND NOT public.submanager_allows(v_manager, auth.uid(), 'can_view_invoices') THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;
    UPDATE public.physical_receipts SET digital_receipt_sent=true,digital_sent_at=now(),sent_via=p_sent_via WHERE id=p_document_id;
  ELSIF p_document_type='invoice' THEN
    SELECT manager_id INTO v_manager FROM public.physical_invoices WHERE id=p_document_id FOR UPDATE;
    IF v_manager IS NULL OR v_manager<>auth.uid() AND NOT public.submanager_allows(v_manager, auth.uid(), 'can_view_invoices') THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;
    UPDATE public.physical_invoices SET digital_receipt_sent=true,digital_sent_at=now(),sent_via=p_sent_via WHERE id=p_document_id;
  ELSE RAISE EXCEPTION 'Invalid document type' USING ERRCODE='22023'; END IF;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  RETURN jsonb_build_object('success',v_rows=1,'id',p_document_id);
END; $function$;

CREATE OR REPLACE FUNCTION public.process_payer_payment_atomic(p_payer_party_id uuid, p_amount numeric, p_payment_method text, p_payment_date date, p_reference text, p_allocations jsonb, p_phone text DEFAULT NULL::text, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_tx uuid; v_receipt uuid; v_receipt_no text; v_total numeric:=0; v_item jsonb; v_invoice record; v_alloc numeric; v_party public.payment_parties%ROWTYPE; v_unit uuid; v_property uuid;
BEGIN
  SELECT * INTO v_party FROM public.payment_parties WHERE id=p_payer_party_id;
  IF v_party.id IS NULL THEN RAISE EXCEPTION 'Payer not found' USING ERRCODE='P0002'; END IF;
  IF auth.role() <> 'service_role' AND NOT (v_party.user_id=auth.uid() OR v_party.manager_id=auth.uid() OR public.submanager_allows(v_party.manager_id, auth.uid(), 'can_record_payments')) THEN
    RAISE EXCEPTION 'Payer is not accessible to this user' USING ERRCODE='42501';
  END IF;
  IF p_amount IS NULL OR p_amount<=0 THEN RAISE EXCEPTION 'Payment amount must be greater than zero' USING ERRCODE='22003'; END IF;
  IF jsonb_typeof(p_allocations)<>'array' OR jsonb_array_length(p_allocations)=0 THEN RAISE EXCEPTION 'At least one invoice allocation is required' USING ERRCODE='22023'; END IF;

  INSERT INTO public.payment_transactions(tenant_id,manager_id,unit_id,property_id,unit_number,amount,payment_type,payment_method,phone_number,bank_reference,status,initiated_at,completed_at,recorded_by,notes,payer_party_id)
  SELECT NULL, p.manager_id, NULL, NULL, NULL, round(p_amount,2), p_payment_method,p_payment_method,COALESCE(p_phone,''),p_reference,'completed',now(),now(),auth.uid(),p_notes,p_payer_party_id
  FROM public.payment_parties p WHERE p.id=p_payer_party_id
  RETURNING id INTO v_tx;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_allocations)
  LOOP
    SELECT i.* INTO v_invoice FROM public.invoices i WHERE i.id=(v_item->>'invoice_id')::uuid FOR UPDATE;
    IF v_invoice.id IS NULL THEN RAISE EXCEPTION 'Invoice % not found',(v_item->>'invoice_id'); END IF;
    IF auth.role() <> 'service_role' AND NOT (v_invoice.manager_id=v_party.manager_id OR public.submanager_allows(v_invoice.manager_id, auth.uid(), 'can_record_payments') OR (v_party.user_id=auth.uid() AND v_party.party_type='tenant' AND v_invoice.tenant_id=auth.uid()) OR EXISTS (SELECT 1 FROM public.payer_unit_links pul WHERE pul.payer_party_id=p_payer_party_id AND pul.unit_id=(SELECT unit_id FROM public.leases WHERE id=v_invoice.lease_id) AND pul.is_active)) THEN
      RAISE EXCEPTION 'Payer is not authorised for invoice %',v_invoice.invoice_number USING ERRCODE='42501';
    END IF;
    v_alloc:=round((v_item->>'amount')::numeric,2);
    IF v_alloc<=0 OR v_alloc>round(COALESCE(v_invoice.balance_due,v_invoice.amount),2) THEN RAISE EXCEPTION 'Invalid allocation for invoice %',(v_invoice.invoice_number); END IF;
    v_unit:=NULL; v_property:=NULL;
    SELECT l.unit_id,l.property_id INTO v_unit,v_property FROM public.leases l WHERE l.id=v_invoice.lease_id;
    UPDATE public.invoices SET paid_amount=round(COALESCE(paid_amount,0)+v_alloc,2),balance_due=GREATEST(round(COALESCE(balance_due,amount)-v_alloc,2),0),status=CASE WHEN round(COALESCE(balance_due,amount)-v_alloc,2)<=0 THEN 'paid' ELSE 'partially_paid' END,paid_date=CASE WHEN round(COALESCE(balance_due,amount)-v_alloc,2)<=0 THEN COALESCE(p_payment_date,current_date) ELSE paid_date END,updated_at=now() WHERE id=v_invoice.id;
    INSERT INTO public.payment_allocations(transaction_id,invoice_id,tenant_id,manager_id,allocated_amount,closes_invoice,payer_party_id,unit_id,property_id)
    VALUES(v_tx,v_invoice.id,v_invoice.tenant_id,v_invoice.manager_id,v_alloc,round(COALESCE(v_invoice.balance_due,v_invoice.amount)-v_alloc,2)<=0,p_payer_party_id,v_unit,v_property);
    v_total:=v_total+v_alloc;
  END LOOP;

  IF round(v_total,2)<>round(p_amount,2) THEN RAISE EXCEPTION 'Payment total % does not equal allocation total %',p_amount,v_total; END IF;

  v_receipt_no:='RCP-'||to_char(current_date,'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
  INSERT INTO public.issued_payment_receipts(transaction_id,receipt_number,payer_party_id,total_amount) VALUES(v_tx,v_receipt_no,p_payer_party_id,p_amount) RETURNING id INTO v_receipt;
  INSERT INTO public.payment_receipt_recipients(receipt_id,recipient_type,recipient_user_id,delivery_channel) VALUES(v_receipt,'payer',v_party.user_id,'in_app') ON CONFLICT DO NOTHING;
  INSERT INTO public.payment_receipt_recipients(receipt_id,recipient_type,recipient_user_id,delivery_channel)
  SELECT v_receipt,'tenant',l.tenant_id,'in_app' FROM public.payment_allocations pa JOIN public.invoices i ON i.id=pa.invoice_id JOIN public.leases l ON l.id=i.lease_id WHERE pa.transaction_id=v_tx AND l.tenant_id IS NOT NULL GROUP BY l.tenant_id ON CONFLICT DO NOTHING;
  INSERT INTO public.payment_receipt_recipients(receipt_id,recipient_type,recipient_user_id,delivery_channel)
  SELECT DISTINCT v_receipt,'landlord',pl.landlord_user_id,'in_app' FROM public.payment_allocations pa JOIN public.properties p ON p.id=pa.property_id JOIN public.property_landlords pl ON pl.property_id=p.id WHERE pa.transaction_id=v_tx ON CONFLICT DO NOTHING;
  INSERT INTO public.payment_receipt_recipients(receipt_id,recipient_type,recipient_user_id,delivery_channel)
  SELECT v_receipt,'manager',p.manager_id,'in_app' FROM public.payment_allocations pa JOIN public.properties p ON p.id=pa.property_id WHERE pa.transaction_id=v_tx AND p.manager_id IS NOT NULL GROUP BY p.manager_id ON CONFLICT DO NOTHING;

  PERFORM public.notify_payment_receipt_recipients_atomic(v_receipt);

  RETURN jsonb_build_object('success',true,'transaction_id',v_tx,'receipt_id',v_receipt,'receipt_number',v_receipt_no,'total_allocated',v_total,'allocation_count',(SELECT count(*) FROM public.payment_allocations WHERE transaction_id=v_tx));
END $function$;

CREATE OR REPLACE FUNCTION public.process_payment_atomic_core(p_tenant_id uuid, p_manager_id uuid, p_amount numeric, p_payment_method text, p_payment_date date, p_reference text, p_invoice_id uuid DEFAULT NULL::uuid, p_invoice_ids uuid[] DEFAULT NULL::uuid[], p_unit_id uuid DEFAULT NULL::uuid, p_property_id uuid DEFAULT NULL::uuid, p_unit_number text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_recorded_by uuid DEFAULT NULL::uuid, p_notes text DEFAULT NULL::text, p_existing_transaction_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_transaction_id uuid;
  v_existing_tx record;
  v_allocations jsonb := '[]'::jsonb;
  v_remaining numeric;
  v_allocation_amount numeric;
  v_invoice_record record;
  v_credit_after numeric := 0;
  v_is_authorized boolean := false;
  v_payable text[] := ARRAY['pending', 'overdue', 'partially_paid'];
BEGIN
  v_remaining := round(coalesce(p_amount, 0), 2);
  IF v_remaining <= 0 THEN
    RAISE EXCEPTION 'Invalid payment amount: must be greater than zero' USING ERRCODE = '22003';
  END IF;

  IF auth.role() = 'service_role' THEN
    v_is_authorized := true;
  ELSE
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.user_roles
      WHERE user_id = auth.uid() AND tenant_id = p_tenant_id AND role = 'tenant'
    ) OR auth.uid() = p_tenant_id THEN
      v_is_authorized := true;
    ELSIF (p_manager_id = auth.uid() OR public.submanager_allows(p_manager_id, auth.uid(), 'can_record_payments')) AND EXISTS (
      SELECT 1 FROM public.tenants
      WHERE id = p_tenant_id AND manager_id = p_manager_id
    ) THEN
      v_is_authorized := true;
    END IF;
    IF NOT v_is_authorized THEN
      RAISE EXCEPTION 'Unauthorized payment processing attempt' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Serialize the same tenant/reference pair so concurrent callbacks cannot both create a new payment.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_tenant_id::text || ':' || coalesce(p_reference, ''), 0));

  IF p_existing_transaction_id IS NOT NULL THEN
    SELECT id, tenant_id, manager_id, status, amount
    INTO v_existing_tx
    FROM public.payment_transactions
    WHERE id = p_existing_transaction_id
    FOR UPDATE;

    IF v_existing_tx.id IS NULL THEN
      RAISE EXCEPTION 'Existing payment transaction not found' USING ERRCODE = 'P0002';
    END IF;
    IF v_existing_tx.tenant_id IS DISTINCT FROM p_tenant_id
       OR v_existing_tx.manager_id IS DISTINCT FROM p_manager_id THEN
      RAISE EXCEPTION 'Payment transaction ownership mismatch' USING ERRCODE = '42501';
    END IF;

    IF EXISTS (SELECT 1 FROM public.payment_allocations WHERE transaction_id = p_existing_transaction_id) THEN
      RETURN jsonb_build_object(
        'success', true, 'idempotent', true,
        'transaction_id', p_existing_transaction_id,
        'allocations', '[]'::jsonb, 'advance_credit', 0,
        'total_allocated', 0
      );
    END IF;

    IF v_existing_tx.status <> 'pending' THEN
      RAISE EXCEPTION 'Payment transaction is not pending and has no allocations' USING ERRCODE = '55000';
    END IF;

    UPDATE public.payment_transactions SET
      payment_type = COALESCE(p_payment_method, payment_type),
      payment_method = COALESCE(p_payment_method, payment_method),
      bank_reference = COALESCE(NULLIF(p_reference, ''), bank_reference),
      unit_id = COALESCE(p_unit_id, unit_id),
      property_id = COALESCE(p_property_id, property_id),
      unit_number = COALESCE(p_unit_number, unit_number),
      amount = v_remaining,
      status = 'completed',
      completed_at = COALESCE(completed_at, now()),
      updated_at = now()
    WHERE id = p_existing_transaction_id;
    v_transaction_id := p_existing_transaction_id;
  ELSE
    SELECT id INTO v_existing_tx
    FROM public.payment_transactions
    WHERE tenant_id = p_tenant_id AND bank_reference = p_reference AND status = 'completed'
    FOR UPDATE;
    IF v_existing_tx.id IS NOT NULL THEN
      RETURN jsonb_build_object(
        'success', true, 'idempotent', true,
        'transaction_id', v_existing_tx.id,
        'allocations', '[]'::jsonb, 'advance_credit', 0,
        'total_allocated', 0
      );
    END IF;

    INSERT INTO public.payment_transactions (
      tenant_id, manager_id, unit_id, property_id, unit_number,
      amount, payment_type, payment_method, phone_number,
      bank_reference, status, initiated_at, completed_at,
      recorded_by, notes
    ) VALUES (
      p_tenant_id, p_manager_id, p_unit_id, p_property_id, p_unit_number,
      v_remaining, p_payment_method, p_payment_method, COALESCE(p_phone, ''),
      p_reference, 'completed', now(), now(), COALESCE(p_recorded_by, auth.uid()), p_notes
    ) RETURNING id INTO v_transaction_id;
  END IF;

  IF p_invoice_ids IS NOT NULL AND array_length(p_invoice_ids, 1) > 0 THEN
    FOR v_invoice_record IN
      SELECT id, balance_due
      FROM public.invoices
      WHERE id = ANY(p_invoice_ids) AND tenant_id = p_tenant_id AND status = ANY(v_payable)
      ORDER BY due_date ASC
      FOR UPDATE
    LOOP
      SELECT public.process_invoice_payment(v_invoice_record.id, v_transaction_id, v_remaining)
      INTO v_allocation_amount;
      IF v_allocation_amount > 0 THEN
        v_allocations := v_allocations || jsonb_build_array(jsonb_build_object(
          'invoice_id', v_invoice_record.id,
          'amount', v_allocation_amount,
          'closed', round(coalesce(v_invoice_record.balance_due, 0) - v_allocation_amount, 2) <= 0
        ));
        v_remaining := round(v_remaining - v_allocation_amount, 2);
      END IF;
      IF v_remaining <= 0 THEN EXIT; END IF;
    END LOOP;
  ELSIF p_invoice_id IS NOT NULL THEN
    SELECT id, balance_due INTO v_invoice_record
    FROM public.invoices
    WHERE id = p_invoice_id AND tenant_id = p_tenant_id AND status = ANY(v_payable)
    FOR UPDATE;
    IF v_invoice_record.id IS NOT NULL THEN
      SELECT public.process_invoice_payment(v_invoice_record.id, v_transaction_id, v_remaining)
      INTO v_allocation_amount;
      IF v_allocation_amount > 0 THEN
        v_allocations := v_allocations || jsonb_build_array(jsonb_build_object(
          'invoice_id', v_invoice_record.id,
          'amount', v_allocation_amount,
          'closed', round(coalesce(v_invoice_record.balance_due, 0) - v_allocation_amount, 2) <= 0
        ));
        v_remaining := round(v_remaining - v_allocation_amount, 2);
      END IF;
    END IF;
  ELSE
    FOR v_invoice_record IN
      SELECT id, balance_due
      FROM public.invoices
      WHERE tenant_id = p_tenant_id AND status = ANY(v_payable)
      ORDER BY due_date ASC
      FOR UPDATE
    LOOP
      EXIT WHEN v_remaining <= 0;
      SELECT public.process_invoice_payment(v_invoice_record.id, v_transaction_id, v_remaining)
      INTO v_allocation_amount;
      IF v_allocation_amount > 0 THEN
        v_allocations := v_allocations || jsonb_build_array(jsonb_build_object(
          'invoice_id', v_invoice_record.id,
          'amount', v_allocation_amount,
          'closed', round(coalesce(v_invoice_record.balance_due, 0) - v_allocation_amount, 2) <= 0
        ));
        v_remaining := round(v_remaining - v_allocation_amount, 2);
      END IF;
    END LOOP;
  END IF;

  IF v_remaining > 0 THEN
    SELECT coalesce((
      SELECT balance_after FROM public.tenant_credit_ledger
      WHERE tenant_id = p_tenant_id
      ORDER BY created_at DESC, id DESC
      LIMIT 1
    ), 0) INTO v_credit_after;
    v_credit_after := round(v_credit_after + v_remaining, 2);
    INSERT INTO public.tenant_credit_ledger (
      tenant_id, manager_id, property_id, transaction_id,
      entry_type, amount, balance_after, description
    ) VALUES (
      p_tenant_id, p_manager_id, p_property_id, v_transaction_id,
      'credit', v_remaining, v_credit_after,
      'Advance payment credit from ' || p_reference
    ) ON CONFLICT DO NOTHING;
    UPDATE public.payment_transactions SET
      is_advance = true, credit_amount = v_remaining,
      allocated_amount = round(p_amount - v_remaining, 2), updated_at = now()
    WHERE id = v_transaction_id;
  ELSE
    UPDATE public.payment_transactions SET
      is_partial = EXISTS (
        SELECT 1 FROM public.payment_allocations WHERE transaction_id = v_transaction_id AND closes_invoice = false
      ),
      allocated_amount = round(p_amount, 2), updated_at = now()
    WHERE id = v_transaction_id;
  END IF;

  RETURN jsonb_build_object(
    'success', true, 'idempotent', false,
    'transaction_id', v_transaction_id,
    'allocations', v_allocations,
    'advance_credit', greatest(v_remaining, 0),
    'credit_balance', v_credit_after,
    'total_allocated', round(p_amount, 2) - greatest(v_remaining, 0)
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.queue_collection_recovery_communication_atomic(p_case_id uuid, p_channel text, p_scheduled_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid:=auth.uid(); v_case public.collection_recovery_cases%ROWTYPE; v_invoice public.invoices%ROWTYPE;
  v_tenant record; v_ok boolean; v_recipient text; v_subject text; v_message text; v_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_channel NOT IN ('sms','email') THEN RAISE EXCEPTION 'Unsupported communication channel' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_case FROM public.collection_recovery_cases WHERE id=p_case_id FOR UPDATE;
  IF v_case.id IS NULL THEN RAISE EXCEPTION 'Recovery case not found' USING ERRCODE='P0002'; END IF;
  SELECT v_case.manager_id=v_uid OR public.submanager_allows(v_case.manager_id, v_uid, 'can_record_payments') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Recovery communication scope unauthorized' USING ERRCODE='42501'; END IF;
  SELECT * INTO v_invoice FROM public.invoices WHERE id=v_case.invoice_id;
  IF v_invoice.id IS NULL THEN RAISE EXCEPTION 'Invoice not found' USING ERRCODE='P0002'; END IF;
  SELECT t.name,t.email,t.phone INTO v_tenant FROM public.tenants t WHERE t.id=v_invoice.tenant_id;
  IF p_channel='sms' THEN v_recipient:=nullif(trim(coalesce(v_tenant.phone,'')),''); ELSE v_recipient:=nullif(trim(coalesce(v_tenant.email,'')),''); END IF;
  IF v_recipient IS NULL THEN RAISE EXCEPTION 'No recipient contact is configured for this tenant' USING ERRCODE='22023'; END IF;
  v_subject:=format('Payment reminder — Invoice %s',coalesce(v_invoice.invoice_number,'invoice'));
  v_message:=format('Dear %s, your invoice %s has an outstanding balance of %s and is overdue by %s day(s). Please arrange payment or contact your property manager if payment is already in progress.',coalesce(v_tenant.name,'Tenant'),coalesce(v_invoice.invoice_number,'N/A'),greatest(0,coalesce(v_invoice.balance_due,0))::text,greatest(0,current_date-coalesce(v_invoice.due_date,current_date))::text);
  INSERT INTO public.collection_recovery_communications(manager_id,recovery_case_id,channel,recipient,recipient_name,subject,message,scheduled_at)
  VALUES(v_case.manager_id,v_case.id,p_channel,v_recipient,coalesce(v_tenant.name,'Tenant'),v_subject,v_message,coalesce(p_scheduled_at,now())) RETURNING id INTO v_id;
  RETURN jsonb_build_object('id',v_id,'channel',p_channel,'recipient',v_recipient,'scheduled_at',coalesce(p_scheduled_at,now()));
END $function$;

CREATE OR REPLACE FUNCTION public.queue_tenant_service_recovery_followup_atomic(p_case_id uuid, p_channel text, p_subject text, p_body text, p_scheduled_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_case public.tenant_service_recovery_cases%ROWTYPE; v_allowed boolean; v_id uuid;
BEGIN
  IF v_uid IS NULL OR auth.role()<>'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_channel NOT IN ('in_app','sms','email','whatsapp') THEN RAISE EXCEPTION 'Invalid communication channel' USING ERRCODE='22023'; END IF;
  IF NULLIF(trim(p_body),'') IS NULL THEN RAISE EXCEPTION 'Follow-up message is required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_case FROM public.tenant_service_recovery_cases WHERE id=p_case_id FOR UPDATE;
  IF v_case.id IS NULL THEN RAISE EXCEPTION 'Recovery case not found' USING ERRCODE='P0002'; END IF;
  SELECT v_case.manager_id=v_uid OR public.submanager_allows(v_case.manager_id, v_uid, 'can_manage_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN RAISE EXCEPTION 'Recovery case scope unauthorized' USING ERRCODE='42501'; END IF;
  INSERT INTO public.tenant_service_recovery_communications(case_id,manager_id,tenant_id,channel,subject,body,scheduled_at,created_by)
  VALUES(v_case.id,v_case.manager_id,v_case.tenant_id,p_channel,NULLIF(trim(p_subject),''),trim(p_body),COALESCE(p_scheduled_at,now()),v_uid)
  RETURNING id INTO v_id;
  UPDATE public.tenant_service_recovery_cases SET status=CASE WHEN status='open' THEN 'contacted' ELSE status END,first_contacted_at=COALESCE(first_contacted_at,now()),updated_at=now() WHERE id=v_case.id;
  RETURN jsonb_build_object('id',v_id,'case_id',v_case.id,'status','queued');
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_collection_promise_atomic(p_case_id uuid, p_amount numeric, p_due_date date, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_case public.collection_recovery_cases%ROWTYPE; v_ok boolean; v_balance numeric;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_amount<=0 OR p_due_date<current_date THEN RAISE EXCEPTION 'Promise amount/date invalid' USING ERRCODE='22023'; END IF;
  SELECT c.* INTO v_case FROM public.collection_recovery_cases c WHERE c.id=p_case_id FOR UPDATE;
  IF v_case.id IS NULL THEN RAISE EXCEPTION 'Recovery case not found' USING ERRCODE='P0002'; END IF;
  SELECT greatest(0,coalesce(i.balance_due,0)) INTO v_balance FROM public.invoices i WHERE i.id=v_case.invoice_id;
  SELECT v_case.manager_id=v_uid OR public.submanager_allows(v_case.manager_id, v_uid, 'can_record_payments') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Recovery case scope unauthorized' USING ERRCODE='42501'; END IF;
  IF p_amount>v_balance+0.01 THEN RAISE EXCEPTION 'Promise exceeds outstanding balance' USING ERRCODE='22023'; END IF;
  UPDATE public.collection_recovery_cases SET stage='promise_to_pay',promise_amount=p_amount,promise_due_date=p_due_date,promise_notes=coalesce(p_notes,''),next_action_at=p_due_date::timestamptz,updated_at=now() WHERE id=p_case_id;
  RETURN jsonb_build_object('id',p_case_id,'stage','promise_to_pay','promise_amount',p_amount,'promise_due_date',p_due_date);
END $function$;

CREATE OR REPLACE FUNCTION public.recover_payment_transaction_atomic(p_transaction_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v public.payment_transactions%ROWTYPE;
  v_uid uuid:=auth.uid();
  v_manager uuid;
  v_receipt public.issued_payment_receipts%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT * INTO v FROM public.payment_transactions WHERE id=p_transaction_id FOR UPDATE;
  IF v.id IS NULL THEN RAISE EXCEPTION 'Payment transaction not found' USING ERRCODE='P0002'; END IF;
  v_manager:=v.manager_id;
  IF v_uid<>v_manager AND NOT public.submanager_allows(v_manager, v_uid, 'can_record_payments') THEN
    RAISE EXCEPTION 'Payment recovery scope unauthorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_receipt FROM public.issued_payment_receipts WHERE transaction_id=v.id LIMIT 1;
  RETURN jsonb_build_object(
    'transaction_id',v.id,
    'status',v.status,
    'amount',v.amount,
    'payment_reference',COALESCE(v.mpesa_receipt_number,v.bank_reference,v.checkout_request_id::text),
    'payer_party_id',v.payer_party_id,
    'receipt_id',v_receipt.id,
    'receipt_number',v_receipt.receipt_number,
    'receipt_delivery_status',v_receipt.delivery_status,
    'recoverable',v.status IN ('completed','failed') AND v_receipt.id IS NULL
  );
END $function$;

CREATE OR REPLACE FUNCTION public.refresh_manager_stats(p_manager_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid() 
       AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_view_invoices') 
       AND NOT EXISTS (
         SELECT 1 FROM public.user_roles 
         WHERE user_id = auth.uid() AND role IN ('webhost', 'platform_admin')
       ) THEN
      RAISE EXCEPTION 'Unauthorized: Manager mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  UPDATE public.manager_profiles
  SET
    property_count = (SELECT COUNT(*) FROM public.properties WHERE manager_id = p_manager_id),
    unit_count     = (SELECT COUNT(*) FROM public.units u JOIN public.properties p ON p.id = u.property_id WHERE p.manager_id = p_manager_id),
    tenant_count   = (SELECT COUNT(*) FROM public.tenants WHERE manager_id = p_manager_id AND status = 'active'),
    last_active_at = now(),
    updated_at     = now()
  WHERE manager_user_id = p_manager_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.review_manager_assurance_atomic(p_review_id uuid, p_target_status text, p_decision_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_review public.management_assurance_reviews%ROWTYPE;
  v_ok boolean;
BEGIN
  IF v_uid IS NULL OR p_target_status NOT IN ('in_review','approved','rejected') THEN RAISE EXCEPTION 'Invalid assurance review transition' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_review FROM public.management_assurance_reviews WHERE id=p_review_id FOR UPDATE;
  IF v_review.id IS NULL THEN RAISE EXCEPTION 'Assurance review not found' USING ERRCODE='P0002'; END IF;
  SELECT v_review.manager_id=v_uid OR public.submanager_allows(v_review.manager_id, v_uid, 'MANAGER_ONLY') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Assurance review unauthorized' USING ERRCODE='42501'; END IF;
  IF p_target_status='approved' AND v_review.control_score < 80 THEN RAISE EXCEPTION 'Assurance review requires a control score of at least 80 to approve' USING ERRCODE='22023'; END IF;
  UPDATE public.management_assurance_reviews
  SET status=p_target_status,reviewer_id=v_uid,reviewed_at=CASE WHEN p_target_status IN ('approved','rejected') THEN now() ELSE NULL END,decision_note=COALESCE(NULLIF(trim(p_decision_note),''),decision_note),updated_at=now()
  WHERE id=v_review.id RETURNING * INTO v_review;
  INSERT INTO public.activity_logs(actor_id,actor_role,actor_email,action,entity_type,entity_id,manager_id,metadata)
  VALUES(v_uid,COALESCE((SELECT role::text FROM public.user_roles WHERE user_id=v_uid AND approval_status='approved' ORDER BY CASE role::text WHEN 'webhost' THEN 1 WHEN 'manager' THEN 2 WHEN 'submanager' THEN 3 ELSE 4 END LIMIT 1),'system'),auth.jwt()->>'email','assurance_review_'||p_target_status,'management_assurance_review',v_review.id,v_review.manager_id,jsonb_build_object('control_score',v_review.control_score,'decision_note',v_review.decision_note));
  RETURN jsonb_build_object('ok',true,'id',v_review.id,'status',v_review.status,'control_score',v_review.control_score,'reviewed_at',v_review.reviewed_at);
END $function$;

CREATE OR REPLACE FUNCTION public.save_billing_due_configuration_atomic(p_id uuid, p_scope_type text, p_scope_id uuid, p_property_id uuid, p_payload jsonb)
 RETURNS billing_due_configurations
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.billing_due_configurations%ROWTYPE; v_uid uuid:=auth.uid(); v_manager uuid; v_landlord uuid; v_lease public.leases%ROWTYPE;
BEGIN
  IF v_uid IS NULL OR auth.role()<>'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_scope_type NOT IN ('manager','landlord','tenancy') THEN RAISE EXCEPTION 'Invalid billing configuration scope' USING ERRCODE='22023'; END IF;
  IF COALESCE((p_payload->>'due_day_of_month')::int,1) NOT BETWEEN 1 AND 28
     OR COALESCE((p_payload->>'overdue_after_days')::int,0) NOT BETWEEN 0 AND 90
     OR COALESCE((p_payload->>'reminder_before_days')::int,3) NOT BETWEEN 0 AND 30
     OR COALESCE((p_payload->>'overdue_reminder_interval_days')::int,3) NOT BETWEEN 1 AND 30 THEN
    RAISE EXCEPTION 'Invalid due/overdue configuration' USING ERRCODE='22023';
  END IF;
  IF p_scope_type='manager' THEN
    IF p_scope_id<>v_uid AND NOT EXISTS(SELECT 1 FROM public.admin_permissions ap WHERE ap.user_id=v_uid AND ap.admin_level IN ('super_admin','admin')) THEN RAISE EXCEPTION 'Manager configuration unauthorized' USING ERRCODE='42501'; END IF;
    v_manager:=p_scope_id;
  ELSIF p_scope_type='landlord' THEN
    IF NOT EXISTS(SELECT 1 FROM public.property_landlords pl WHERE pl.landlord_user_id=p_scope_id AND (pl.property_id=p_property_id OR p_property_id IS NULL)) THEN RAISE EXCEPTION 'Landlord is not linked to this property' USING ERRCODE='42501'; END IF;
    IF p_scope_id<>v_uid AND NOT EXISTS(SELECT 1 FROM public.properties p WHERE p.id=p_property_id AND (p.manager_id=v_uid OR public.submanager_allows(p.manager_id, v_uid, 'MANAGER_ONLY'))) THEN RAISE EXCEPTION 'Landlord configuration unauthorized' USING ERRCODE='42501'; END IF;
    v_landlord:=p_scope_id;
  ELSE
    SELECT * INTO v_lease FROM public.leases WHERE id=p_scope_id;
    IF v_lease.id IS NULL THEN RAISE EXCEPTION 'Tenancy not found' USING ERRCODE='P0002'; END IF;
    IF NOT (v_lease.manager_id=v_uid OR public.submanager_allows(v_lease.manager_id, v_uid, 'MANAGER_ONLY')) THEN RAISE EXCEPTION 'Tenancy configuration unauthorized' USING ERRCODE='42501'; END IF;
  END IF;
  INSERT INTO public.billing_due_configurations(id,manager_user_id,landlord_user_id,lease_id,property_id,due_day_of_month,overdue_after_days,reminder_before_days,overdue_reminder_interval_days,is_active)
  VALUES(
    COALESCE(p_id,gen_random_uuid()),
    CASE WHEN p_scope_type='manager' THEN p_scope_id ELSE NULL END,
    CASE WHEN p_scope_type='landlord' THEN p_scope_id ELSE NULL END,
    CASE WHEN p_scope_type='tenancy' THEN p_scope_id ELSE NULL END,
    p_property_id,
    COALESCE((p_payload->>'due_day_of_month')::int,1),COALESCE((p_payload->>'overdue_after_days')::int,0),
    COALESCE((p_payload->>'reminder_before_days')::int,3),COALESCE((p_payload->>'overdue_reminder_interval_days')::int,3),COALESCE((p_payload->>'is_active')::boolean,true)
  ) ON CONFLICT(id) DO UPDATE SET property_id=EXCLUDED.property_id,due_day_of_month=EXCLUDED.due_day_of_month,overdue_after_days=EXCLUDED.overdue_after_days,reminder_before_days=EXCLUDED.reminder_before_days,overdue_reminder_interval_days=EXCLUDED.overdue_reminder_interval_days,is_active=EXCLUDED.is_active,updated_at=now()
  RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.save_payment_party_atomic(p_id uuid, p_party_type text, p_display_name text, p_phone text DEFAULT NULL::text, p_email text DEFAULT NULL::text, p_organisation_name text DEFAULT NULL::text, p_reference_code text DEFAULT NULL::text, p_notes text DEFAULT NULL::text)
 RETURNS payment_parties
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.payment_parties%ROWTYPE; v_manager uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_party_type NOT IN ('tenant','employer','family_member','company','institution','sponsor','well_wisher','landlord','other') THEN RAISE EXCEPTION 'Invalid payer type' USING ERRCODE='22023'; END IF;
  SELECT manager_id INTO v_manager FROM public.payment_parties WHERE id=p_id;
  IF p_id IS NOT NULL AND v_manager IS NOT NULL AND v_manager<>auth.uid()
     AND NOT public.submanager_allows(v_manager, auth.uid(), 'can_record_payments') THEN
    RAISE EXCEPTION 'Payer profile unauthorized' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.payment_parties(id,party_type,display_name,phone,email,organisation_name,reference_code,notes,user_id,manager_id)
  VALUES(COALESCE(p_id,gen_random_uuid()),p_party_type,trim(p_display_name),p_phone,p_email,p_organisation_name,p_reference_code,p_notes,
         CASE WHEN p_party_type='tenant' THEN auth.uid() ELSE NULL END,auth.uid())
  ON CONFLICT(id) DO UPDATE SET party_type=EXCLUDED.party_type,display_name=EXCLUDED.display_name,phone=EXCLUDED.phone,email=EXCLUDED.email,organisation_name=EXCLUDED.organisation_name,reference_code=EXCLUDED.reference_code,notes=EXCLUDED.notes,updated_at=now()
  RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.save_property_amenity_charge_atomic(p_charge_id uuid, p_property_id uuid, p_unit_id uuid, p_payload jsonb)
 RETURNS property_amenity_charges
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.property_amenity_charges%ROWTYPE; v_uid uuid:=auth.uid(); v_manager uuid;
BEGIN
  SELECT manager_id INTO v_manager FROM public.properties WHERE id=p_property_id FOR UPDATE;
  IF v_manager IS NULL OR NOT(v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'MANAGER_ONLY')) THEN RAISE EXCEPTION 'Property unauthorized' USING ERRCODE='42501'; END IF;
  IF p_unit_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.units WHERE id=p_unit_id AND property_id=p_property_id) THEN RAISE EXCEPTION 'Unit does not belong to property' USING ERRCODE='22023'; END IF;
  IF nullif(trim(p_payload->>'charge_type'),'') IS NULL OR nullif(trim(p_payload->>'charge_label'),'') IS NULL OR coalesce((p_payload->>'amount')::numeric,0)<0 THEN RAISE EXCEPTION 'Invalid amenity charge' USING ERRCODE='22023'; END IF;
  INSERT INTO public.property_amenity_charges(id,property_id,unit_id,manager_id,charge_type,charge_label,amount,is_active) VALUES(coalesce(p_charge_id,gen_random_uuid()),p_property_id,p_unit_id,v_manager,trim(p_payload->>'charge_type'),trim(p_payload->>'charge_label'),coalesce((p_payload->>'amount')::numeric,0),coalesce((p_payload->>'is_active')::boolean,true))
  ON CONFLICT(id) DO UPDATE SET unit_id=EXCLUDED.unit_id,charge_type=EXCLUDED.charge_type,charge_label=EXCLUDED.charge_label,amount=EXCLUDED.amount,is_active=EXCLUDED.is_active,updated_at=now()
  RETURNING * INTO v; RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.save_property_billing_config_atomic(p_property_id uuid, p_payload jsonb)
 RETURNS property_billing_config
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.property_billing_config%ROWTYPE; v_uid uuid := auth.uid(); v_manager uuid;
BEGIN
  IF v_uid IS NULL OR auth.role() <> 'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT manager_id INTO v_manager FROM public.properties WHERE id=p_property_id FOR UPDATE;
  IF v_manager IS NULL OR NOT (v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'MANAGER_ONLY')) THEN RAISE EXCEPTION 'Property unauthorized' USING ERRCODE='42501'; END IF;
  IF coalesce(p_payload->>'invoice_mode','compiled') NOT IN ('compiled','separate','rent_only','grouped') THEN RAISE EXCEPTION 'Invalid invoice mode' USING ERRCODE='22023'; END IF;
  IF coalesce((p_payload->>'due_day_of_month')::int,1) NOT BETWEEN 1 AND 28 OR coalesce((p_payload->>'auto_generate_day')::int,25) NOT BETWEEN 1 AND 28 THEN RAISE EXCEPTION 'Invalid billing day' USING ERRCODE='22023'; END IF;
  IF coalesce((p_payload->>'grace_period_days')::int,0)<0 OR coalesce((p_payload->>'notify_before_days')::int,0)<0 THEN RAISE EXCEPTION 'Invalid billing intervals' USING ERRCODE='22023'; END IF;
  IF coalesce((p_payload->>'late_penalty_amount')::numeric,0)<0 OR coalesce((p_payload->>'late_penalty_pct')::numeric,0) NOT BETWEEN 0 AND 100 THEN RAISE EXCEPTION 'Invalid penalty' USING ERRCODE='22023'; END IF;
  INSERT INTO public.property_billing_config(property_id,manager_id,invoice_mode,due_day_of_month,grace_period_days,late_penalty_enabled,late_penalty_type,late_penalty_amount,late_penalty_pct,auto_generate_monthly,auto_generate_day,notify_before_days,invoice_prefix,receipt_prefix)
  VALUES(p_property_id,v_manager,coalesce(p_payload->>'invoice_mode','compiled'),coalesce((p_payload->>'due_day_of_month')::int,1),coalesce((p_payload->>'grace_period_days')::int,0),coalesce((p_payload->>'late_penalty_enabled')::boolean,false),coalesce(p_payload->>'late_penalty_type','fixed'),coalesce((p_payload->>'late_penalty_amount')::numeric,0),coalesce((p_payload->>'late_penalty_pct')::numeric,0),coalesce((p_payload->>'auto_generate_monthly')::boolean,true),coalesce((p_payload->>'auto_generate_day')::int,25),coalesce((p_payload->>'notify_before_days')::int,3),coalesce(nullif(trim(p_payload->>'invoice_prefix'),''),'INV'),coalesce(nullif(trim(p_payload->>'receipt_prefix'),''),'RCP'))
  ON CONFLICT(property_id) DO UPDATE SET manager_id=EXCLUDED.manager_id,invoice_mode=EXCLUDED.invoice_mode,due_day_of_month=EXCLUDED.due_day_of_month,grace_period_days=EXCLUDED.grace_period_days,late_penalty_enabled=EXCLUDED.late_penalty_enabled,late_penalty_type=EXCLUDED.late_penalty_type,late_penalty_amount=EXCLUDED.late_penalty_amount,late_penalty_pct=EXCLUDED.late_penalty_pct,auto_generate_monthly=EXCLUDED.auto_generate_monthly,auto_generate_day=EXCLUDED.auto_generate_day,notify_before_days=EXCLUDED.notify_before_days,invoice_prefix=EXCLUDED.invoice_prefix,receipt_prefix=EXCLUDED.receipt_prefix,updated_at=now()
  RETURNING * INTO v; RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.save_property_deduction_atomic(p_deduction_id uuid, p_property_id uuid, p_payload jsonb)
 RETURNS property_deductions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.property_deductions%ROWTYPE; v_uid uuid:=auth.uid(); v_manager uuid;
BEGIN
  SELECT manager_id INTO v_manager FROM public.properties WHERE id=p_property_id FOR UPDATE;
  IF v_manager IS NULL OR NOT(v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'MANAGER_ONLY')) THEN RAISE EXCEPTION 'Property unauthorized' USING ERRCODE='42501'; END IF;
  IF nullif(trim(p_payload->>'deduction_name'),'') IS NULL OR coalesce((p_payload->>'amount')::numeric,0)<0 THEN RAISE EXCEPTION 'Invalid deduction' USING ERRCODE='22023'; END IF;
  IF coalesce(p_payload->>'deduction_type','fixed') NOT IN ('fixed','percentage') THEN RAISE EXCEPTION 'Invalid deduction type' USING ERRCODE='22023'; END IF;
  INSERT INTO public.property_deductions(id,property_id,manager_id,deduction_name,deduction_type,amount,is_recurring,is_active) VALUES(coalesce(p_deduction_id,gen_random_uuid()),p_property_id,v_manager,trim(p_payload->>'deduction_name'),coalesce(p_payload->>'deduction_type','fixed'),coalesce((p_payload->>'amount')::numeric,0),coalesce((p_payload->>'is_recurring')::boolean,true),coalesce((p_payload->>'is_active')::boolean,true))
  ON CONFLICT(id) DO UPDATE SET deduction_name=EXCLUDED.deduction_name,deduction_type=EXCLUDED.deduction_type,amount=EXCLUDED.amount,is_recurring=EXCLUDED.is_recurring,is_active=EXCLUDED.is_active,updated_at=now()
  RETURNING * INTO v; RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.save_tenant_payment_details_atomic(p_tenant_id uuid, p_property_id uuid DEFAULT NULL::uuid, p_unit_id uuid DEFAULT NULL::uuid, p_monthly_rent numeric DEFAULT NULL::numeric, p_house_deposit numeric DEFAULT NULL::numeric, p_water_deposit numeric DEFAULT NULL::numeric, p_other_charges numeric DEFAULT NULL::numeric, p_other_charges_desc text DEFAULT NULL::text, p_payment_day integer DEFAULT 1, p_paybill text DEFAULT NULL::text, p_till text DEFAULT NULL::text, p_account_ref text DEFAULT NULL::text, p_tenancy_type text DEFAULT 'standard'::text, p_grace_period_days integer DEFAULT 0, p_payment_method text DEFAULT 'mpesa'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_tenant public.tenants%ROWTYPE;
  v_existing public.tenant_payment_details%ROWTYPE;
  v_is_authorized boolean := false;
BEGIN
  IF auth.role() NOT IN ('authenticated','service_role') THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_tenant FROM public.tenants WHERE id = p_tenant_id FOR UPDATE;
  IF v_tenant.id IS NULL THEN RAISE EXCEPTION 'Tenant not found' USING ERRCODE='P0002'; END IF;

  IF auth.role() = 'service_role' THEN
    v_is_authorized := true;
  ELSE
    v_is_authorized := v_tenant.manager_id = auth.uid()
      OR public.submanager_allows(v_tenant.manager_id, auth.uid(), 'can_record_payments');
  END IF;
  IF NOT v_is_authorized THEN RAISE EXCEPTION 'Forbidden' USING ERRCODE='42501'; END IF;

  IF p_payment_day NOT BETWEEN 1 AND 28 THEN RAISE EXCEPTION 'Payment day must be between 1 and 28' USING ERRCODE='22023'; END IF;
  IF p_grace_period_days < 0 OR p_grace_period_days > 90 THEN RAISE EXCEPTION 'Invalid grace period' USING ERRCODE='22023'; END IF;
  IF p_monthly_rent IS NOT NULL AND p_monthly_rent < 0 THEN RAISE EXCEPTION 'Invalid monthly rent' USING ERRCODE='22023'; END IF;
  IF p_house_deposit IS NOT NULL AND p_house_deposit < 0 THEN RAISE EXCEPTION 'Invalid house deposit' USING ERRCODE='22023'; END IF;
  IF p_water_deposit IS NOT NULL AND p_water_deposit < 0 THEN RAISE EXCEPTION 'Invalid water deposit' USING ERRCODE='22023'; END IF;
  IF p_other_charges IS NOT NULL AND p_other_charges < 0 THEN RAISE EXCEPTION 'Invalid other charges' USING ERRCODE='22023'; END IF;

  INSERT INTO public.tenant_payment_details (
    tenant_id, manager_id, property_id, unit_id, monthly_rent, house_deposit,
    water_deposit, other_charges, other_charges_desc, deposit_balance,
    payment_day, grace_period_days, payment_method, paybill_number, till_number,
    account_reference, tenancy_type
  ) VALUES (
    p_tenant_id, v_tenant.manager_id, COALESCE(p_property_id,v_tenant.property_id),
    COALESCE(p_unit_id,v_tenant.unit_id), p_monthly_rent, p_house_deposit,
    p_water_deposit, p_other_charges, p_other_charges_desc,
    COALESCE(p_house_deposit,0) + COALESCE(p_water_deposit,0),
    p_payment_day, p_grace_period_days, COALESCE(NULLIF(p_payment_method,''),'mpesa'),
    p_paybill, p_till, p_account_ref, COALESCE(NULLIF(p_tenancy_type,''),'standard')
  )
  ON CONFLICT (tenant_id) DO UPDATE SET
    manager_id = EXCLUDED.manager_id,
    property_id = EXCLUDED.property_id,
    unit_id = EXCLUDED.unit_id,
    monthly_rent = COALESCE(EXCLUDED.monthly_rent, tenant_payment_details.monthly_rent),
    house_deposit = COALESCE(EXCLUDED.house_deposit, tenant_payment_details.house_deposit),
    water_deposit = COALESCE(EXCLUDED.water_deposit, tenant_payment_details.water_deposit),
    other_charges = COALESCE(EXCLUDED.other_charges, tenant_payment_details.other_charges),
    other_charges_desc = COALESCE(EXCLUDED.other_charges_desc, tenant_payment_details.other_charges_desc),
    deposit_balance = CASE WHEN EXCLUDED.house_deposit IS NOT NULL OR EXCLUDED.water_deposit IS NOT NULL
      THEN COALESCE(EXCLUDED.house_deposit, tenant_payment_details.house_deposit,0) + COALESCE(EXCLUDED.water_deposit, tenant_payment_details.water_deposit,0)
      ELSE tenant_payment_details.deposit_balance END,
    payment_day = EXCLUDED.payment_day,
    grace_period_days = EXCLUDED.grace_period_days,
    payment_method = EXCLUDED.payment_method,
    paybill_number = COALESCE(EXCLUDED.paybill_number, tenant_payment_details.paybill_number),
    till_number = COALESCE(EXCLUDED.till_number, tenant_payment_details.till_number),
    account_reference = COALESCE(EXCLUDED.account_reference, tenant_payment_details.account_reference),
    tenancy_type = EXCLUDED.tenancy_type,
    updated_at = now();

  SELECT * INTO v_existing FROM public.tenant_payment_details WHERE tenant_id = p_tenant_id;
  RETURN jsonb_build_object('success',true,'tenant_id',p_tenant_id,'payment_details_id',v_existing.id);
END; $function$;

CREATE OR REPLACE FUNCTION public.send_lease_renewal_case_atomic(p_case_id uuid)
 RETURNS lease_renewal_cases
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v public.lease_renewal_cases%ROWTYPE; n public.tenant_notices%ROWTYPE; uid uuid:=auth.uid();
BEGIN
  SELECT * INTO v FROM public.lease_renewal_cases WHERE id=p_case_id FOR UPDATE;
  IF NOT FOUND OR NOT (v.manager_id=uid OR public.submanager_allows(v.manager_id, uid, 'can_send_notices')) THEN RAISE EXCEPTION 'Renewal case not found or unauthorized' USING ERRCODE='42501'; END IF;
  IF v.status NOT IN ('draft','sent','negotiating') THEN RAISE EXCEPTION 'Renewal case cannot be sent in its current state' USING ERRCODE='22023'; END IF;
  SELECT * INTO n FROM public.tenant_notices WHERE id=v.notice_id FOR UPDATE;
  IF FOUND THEN UPDATE public.tenant_notices SET status='sent',sent_at=COALESCE(sent_at,now()) WHERE id=n.id; END IF;
  UPDATE public.lease_renewal_cases SET status='sent',updated_at=now() WHERE id=v.id RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.sync_collection_recovery_cases_atomic(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid:=auth.uid(); v_manager uuid:=coalesce(p_manager_id,v_uid); v_ok boolean; v_created integer:=0; r record;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_record_payments') INTO v_ok;
  IF NOT coalesce(v_ok,false) THEN RAISE EXCEPTION 'Collection recovery scope unauthorized' USING ERRCODE='42501'; END IF;
  FOR r IN SELECT i.id,i.due_date,i.balance_due FROM public.invoices i WHERE i.manager_id=v_manager AND i.status NOT IN ('paid','cancelled') AND coalesce(i.balance_due,0)>0 AND i.due_date<current_date ORDER BY i.due_date ASC LIMIT 250 LOOP
    INSERT INTO public.collection_recovery_cases(manager_id,invoice_id,priority,next_action_at)
    SELECT v_manager,r.id,CASE WHEN current_date-r.due_date>90 THEN 'critical' WHEN current_date-r.due_date>60 THEN 'high' ELSE 'normal' END,now()
    WHERE NOT EXISTS (SELECT 1 FROM public.collection_recovery_cases c WHERE c.invoice_id=r.id AND c.stage NOT IN ('resolved','closed'));
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;
  RETURN jsonb_build_object('created',v_created,'active',(SELECT count(*) FROM public.collection_recovery_cases c WHERE c.manager_id=v_manager AND c.stage NOT IN ('resolved','closed')));
END $function$;

CREATE OR REPLACE FUNCTION public.sync_manager_reconciliation_command_center(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid(); v_manager uuid := COALESCE(p_manager_id,v_uid); v_ok boolean;
  v_created integer := 0; v_reopened integer := 0; v_active integer := 0; r record; v_case_id uuid; v_work_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_view_invoices') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Reconciliation scope unauthorized' USING ERRCODE='42501'; END IF;

  -- Lease without a current invoice in the last 45 days: revenue continuity exception.
  FOR r IN SELECT l.id,l.property,l.unit,l.end_date,l.monthly_rent
    FROM public.leases l
    WHERE l.manager_id=v_manager AND l.status='active'
      AND NOT EXISTS (SELECT 1 FROM public.invoices i WHERE i.manager_id=v_manager AND i.lease_id=l.id AND i.status<>'cancelled' AND i.due_date >= CURRENT_DATE-45)
    LIMIT 200 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'lease_invoice_gap',r.id,'Lease has no recent invoice',
      'Active lease for '||COALESCE(r.property,'Property')||' · '||COALESCE(r.unit,'Unit')||' has no non-cancelled invoice due in the last 45 days.',
      'high',r.end_date::timestamptz,jsonb_build_object('property',r.property,'unit',r.unit,'monthly_rent',r.monthly_rent,'lease_end',r.end_date))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Invoice paid amount must agree with completed allocations.
  FOR r IN SELECT i.id,i.invoice_number,i.amount,i.paid_amount,
      COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa JOIN public.payment_transactions pt ON pt.id=pa.transaction_id WHERE pa.invoice_id=i.id AND pt.status='completed'),0) allocated
    FROM public.invoices i WHERE i.manager_id=v_manager AND i.status<>'cancelled'
    AND ABS(COALESCE(i.paid_amount,0)-COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa JOIN public.payment_transactions pt ON pt.id=pa.transaction_id WHERE pa.invoice_id=i.id AND pt.status='completed'),0))>0.01
    LIMIT 200 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'invoice_payment_gap',r.id,'Invoice payment balance mismatch',
      'Invoice '||r.invoice_number||' has recorded paid amount '||COALESCE(r.paid_amount,0)::text||' but completed allocations total '||COALESCE(r.allocated,0)::text||'.',
      'critical',now(),jsonb_build_object('invoice_number',r.invoice_number,'invoice_amount',r.amount,'paid_amount',r.paid_amount,'allocated_amount',r.allocated))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Completed payment must be fully allocated unless it is explicitly held as credit.
  FOR r IN SELECT pt.id,pt.amount,COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id),0) allocated,COALESCE(pt.credit_amount,0) credit
    FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND pt.status='completed'
    AND ABS(pt.amount-COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id),0)-COALESCE(pt.credit_amount,0))>0.01
    LIMIT 200 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'payment_allocation_gap',r.id,'Payment allocation does not reconcile',
      'Completed payment is not fully represented by invoice allocations plus recorded credit.',
      'critical',now(),jsonb_build_object('payment_amount',r.amount,'allocated_amount',r.allocated,'credit_amount',r.credit))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Bank rows remain exceptions until matched.
  FOR r IN SELECT bt.id,bt.amount,bt.reference,bt.transaction_date FROM public.bank_transactions bt
    WHERE bt.manager_id=v_manager AND bt.matched=false AND bt.transaction_date >= CURRENT_DATE-90 LIMIT 200 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'bank_match_gap',r.id,'Unmatched bank transaction',
      'Bank transaction of '||COALESCE(r.amount,0)::text||' remains unmatched.',
      CASE WHEN r.transaction_date < CURRENT_DATE-7 THEN 'high' ELSE 'medium' END,
      r.transaction_date::timestamptz,jsonb_build_object('amount',r.amount,'reference',r.reference,'transaction_date',r.transaction_date))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Payouts marked paid must have a settlement batch; processing batches need a reference.
  FOR r IN SELECT pr.id,pr.amount,pr.period_start,pr.period_end FROM public.payout_requests pr
    WHERE pr.manager_id=v_manager AND pr.status='paid'
    AND NOT EXISTS (SELECT 1 FROM public.owner_payout_batch_items bi WHERE bi.payout_request_id=pr.id) LIMIT 200 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'payout_settlement_gap',r.id,'Paid payout missing settlement batch',
      'Owner payout is marked paid but is not linked to an owner settlement batch.', 'critical',now(),jsonb_build_object('amount',r.amount,'period_start',r.period_start,'period_end',r.period_end))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  FOR r IN SELECT b.id,b.status,b.settlement_reference,b.net_amount FROM public.owner_payout_batches b
    WHERE b.manager_id=v_manager AND b.status='processing' AND NULLIF(trim(b.settlement_reference),'') IS NULL LIMIT 100 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'payout_settlement_gap',r.id,'Settlement batch missing reference',
      'Processing owner settlement has no external settlement reference.', 'high',now(),jsonb_build_object('net_amount',r.net_amount,'status',r.status))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Open financial close periods with unresolved checks remain visible here.
  FOR r IN SELECT f.id,f.period_start,f.period_end,c.data FROM public.financial_close_periods f
    CROSS JOIN LATERAL (SELECT public.get_manager_financial_close(v_manager,f.period_start,f.period_end) AS data) c
    WHERE f.manager_id=v_manager AND f.status<>'closed' AND COALESCE((c.data->>'ready_to_close')::boolean,false)=false LIMIT 50 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,context)
    VALUES(v_manager,'close_readiness_gap',r.id,'Financial close has unresolved checks',
      'Period '||r.period_start||' → '||r.period_end||' is not ready to close.', 'high',r.period_end::timestamptz,jsonb_build_object('period_start',r.period_start,'period_end',r.period_end,'checks',r.data->'checks'))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Evidence exceptions: visible documents that are unverified or expiring within 30 days.
  FOR r IN SELECT d.id,d.title,d.expires_at,d.verification_status FROM public.landlord_documents d
    WHERE d.manager_id=v_manager AND d.is_visible=true AND (d.verification_status='unverified' OR (d.expires_at IS NOT NULL AND d.expires_at::date BETWEEN CURRENT_DATE AND CURRENT_DATE+30)) LIMIT 200 LOOP
    INSERT INTO public.reconciliation_cases(manager_id,issue_type,source_id,title,description,severity,due_at,evidence_document_id,context)
    VALUES(v_manager,'evidence_gap',r.id,CASE WHEN r.verification_status='unverified' THEN 'Document needs verification' ELSE 'Document nearing expiry' END,
      COALESCE(r.title,'Document')||CASE WHEN r.expires_at IS NOT NULL THEN ' · expires '||r.expires_at::date::text ELSE '' END,
      CASE WHEN r.verification_status='unverified' THEN 'medium' ELSE 'high' END,r.expires_at,r.id,jsonb_build_object('verification_status',r.verification_status,'expires_at',r.expires_at))
    ON CONFLICT (manager_id,issue_type,source_id) WHERE status IN ('open','in_progress') DO UPDATE SET description=EXCLUDED.description,due_at=EXCLUDED.due_at,evidence_document_id=EXCLUDED.evidence_document_id,context=EXCLUDED.context,updated_at=now();
    IF FOUND THEN v_created:=v_created+1; END IF;
  END LOOP;

  -- Auto-resolve open cases when the underlying exception has disappeared.
  UPDATE public.reconciliation_cases c SET status='resolved',resolved_at=now(),resolved_by=v_uid,resolution_note='Automatically resolved by reconciliation scan.',updated_at=now()
  WHERE c.manager_id=v_manager AND c.status IN ('open','in_progress') AND (
    (c.issue_type='lease_invoice_gap' AND NOT EXISTS (SELECT 1 FROM public.leases l WHERE l.id=c.source_id AND l.manager_id=v_manager AND l.status='active' AND NOT EXISTS (SELECT 1 FROM public.invoices i WHERE i.manager_id=v_manager AND i.lease_id=l.id AND i.status<>'cancelled' AND i.due_date>=CURRENT_DATE-45)))
    OR (c.issue_type='invoice_payment_gap' AND NOT EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=c.source_id AND i.manager_id=v_manager AND i.status<>'cancelled' AND ABS(COALESCE(i.paid_amount,0)-COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa JOIN public.payment_transactions pt ON pt.id=pa.transaction_id WHERE pa.invoice_id=i.id AND pt.status='completed'),0))>0.01))
    OR (c.issue_type='payment_allocation_gap' AND NOT EXISTS (SELECT 1 FROM public.payment_transactions pt WHERE pt.id=c.source_id AND pt.manager_id=v_manager AND pt.status='completed' AND ABS(pt.amount-COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id),0)-COALESCE(pt.credit_amount,0))>0.01))
    OR (c.issue_type='bank_match_gap' AND NOT EXISTS (SELECT 1 FROM public.bank_transactions bt WHERE bt.id=c.source_id AND bt.manager_id=v_manager AND bt.matched=false AND bt.transaction_date>=CURRENT_DATE-90))
    OR (c.issue_type='payout_settlement_gap' AND NOT EXISTS (SELECT 1 FROM public.payout_requests pr WHERE pr.id=c.source_id AND pr.manager_id=v_manager AND pr.status='paid' AND NOT EXISTS (SELECT 1 FROM public.owner_payout_batch_items bi WHERE bi.payout_request_id=pr.id)))
    OR (c.issue_type='payout_settlement_gap' AND NOT EXISTS (SELECT 1 FROM public.owner_payout_batches b WHERE b.id=c.source_id AND b.manager_id=v_manager AND b.status='processing' AND NULLIF(trim(b.settlement_reference),'') IS NULL))
    OR (c.issue_type='close_readiness_gap' AND NOT EXISTS (SELECT 1 FROM public.financial_close_periods f WHERE f.id=c.source_id AND f.manager_id=v_manager AND f.status<>'closed' AND COALESCE((public.get_manager_financial_close(v_manager,f.period_start,f.period_end)->>'ready_to_close')::boolean,false)=false))
    OR (c.issue_type='evidence_gap' AND NOT EXISTS (SELECT 1 FROM public.landlord_documents d WHERE d.id=c.source_id AND d.manager_id=v_manager AND d.is_visible=true AND (d.verification_status='unverified' OR (d.expires_at IS NOT NULL AND d.expires_at::date BETWEEN CURRENT_DATE AND CURRENT_DATE+30))))
  );

  -- Convert each active reconciliation case into the existing canonical work queue.
  FOR r IN SELECT c.* FROM public.reconciliation_cases c WHERE c.manager_id=v_manager AND c.status IN ('open','in_progress') LOOP
    v_work_id := r.work_item_id;
    IF v_work_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.operation_work_items w WHERE w.id=v_work_id AND w.status NOT IN ('completed','cancelled')) THEN
      INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,due_at)
      VALUES(v_manager,'reconciliation_case',r.id,r.title,r.description,'/dashboard',r.severity::text,r.due_at)
      ON CONFLICT (manager_id,source_type,source_id) WHERE status NOT IN ('completed','cancelled') DO UPDATE SET title=EXCLUDED.title,description=EXCLUDED.description,due_at=EXCLUDED.due_at,priority=EXCLUDED.priority
      RETURNING id INTO v_work_id;
      UPDATE public.reconciliation_cases SET work_item_id=v_work_id WHERE id=r.id;
    END IF;
  END LOOP;

  SELECT count(*) INTO v_active FROM public.reconciliation_cases WHERE manager_id=v_manager AND status IN ('open','in_progress');
  RETURN jsonb_build_object('created',v_created,'active',v_active);
END $function$;

CREATE OR REPLACE FUNCTION public.sync_operation_work_queue_atomic(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_manager uuid:=COALESCE(p_manager_id,v_uid); v_ok boolean; v_created integer:=0; r record;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_manage_maintenance') INTO v_ok;
 IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Operation work queue scope unauthorized' USING ERRCODE='42501'; END IF;
 FOR r IN SELECT i.id,i.invoice_number,i.amount,i.due_date FROM public.invoices i WHERE i.manager_id=v_manager AND i.status NOT IN('paid','cancelled') AND i.due_date<CURRENT_DATE ORDER BY i.due_date ASC LIMIT 100 LOOP
  INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,due_at,sla_due_at)
  SELECT v_manager,'invoice_overdue',r.id,'Collect overdue invoice '||r.invoice_number,'Invoice is overdue by '||(CURRENT_DATE-r.due_date)||' day(s). Outstanding amount: '||COALESCE(r.amount,0)::text,'/billing?filter=overdue','high',r.due_date::timestamptz,now()+interval '24 hours'
  WHERE NOT EXISTS(SELECT 1 FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.source_type='invoice_overdue' AND w.source_id=r.id AND w.status NOT IN('completed','cancelled')); IF FOUND THEN v_created:=v_created+1; END IF;
 END LOOP;
 FOR r IN SELECT m.id,m.title,m.priority,m.property_name,m.unit_number FROM public.maintenance_requests m WHERE m.manager_id=v_manager AND m.status IN('open','pending','in_progress') ORDER BY CASE WHEN m.priority='urgent' THEN 0 WHEN m.priority='high' THEN 1 ELSE 2 END,m.created_at ASC LIMIT 100 LOOP
  INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,sla_due_at)
  SELECT v_manager,'maintenance',r.id,r.title,COALESCE(r.property_name,'')||CASE WHEN r.unit_number IS NOT NULL THEN ' · Unit '||r.unit_number ELSE '' END,'/maintenance',CASE WHEN r.priority='urgent' THEN 'critical' WHEN r.priority='high' THEN 'high' ELSE 'normal' END,now()+CASE WHEN r.priority='urgent' THEN interval '4 hours' WHEN r.priority='high' THEN interval '24 hours' ELSE interval '72 hours' END
  WHERE NOT EXISTS(SELECT 1 FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.source_type='maintenance' AND w.source_id=r.id AND w.status NOT IN('completed','cancelled')); IF FOUND THEN v_created:=v_created+1; END IF;
 END LOOP;
 FOR r IN SELECT l.id,l.property,l.unit,l.end_date FROM public.leases l WHERE l.manager_id=v_manager AND l.status='active' AND l.end_date BETWEEN CURRENT_DATE AND CURRENT_DATE+30 ORDER BY l.end_date ASC LIMIT 100 LOOP
  INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,due_at,sla_due_at)
  SELECT v_manager,'lease_expiry',r.id,'Renew lease · '||COALESCE(r.property,'Property')||' · '||COALESCE(r.unit,'Unit'),'Lease expires on '||r.end_date::text||'. Review renewal or notice before the deadline.','/leases','high',r.end_date::timestamptz,now()+interval '24 hours'
  WHERE NOT EXISTS(SELECT 1 FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.source_type='lease_expiry' AND w.source_id=r.id AND w.status NOT IN('completed','cancelled')); IF FOUND THEN v_created:=v_created+1; END IF;
 END LOOP;
 FOR r IN SELECT u.id,u.unit_number,u.property_id FROM public.units u WHERE u.status='vacant' LIMIT 100 LOOP
  IF EXISTS(SELECT 1 FROM public.properties p WHERE p.id=r.property_id AND p.manager_id=v_manager) THEN
   INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,sla_due_at)
   SELECT v_manager,'vacancy',r.id,'Fill vacant unit '||r.unit_number,'Unit is currently vacant and requires marketing or placement.','/properties','normal',now()+interval '72 hours'
   WHERE NOT EXISTS(SELECT 1 FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.source_type='vacancy' AND w.source_id=r.id AND w.status NOT IN('completed','cancelled')); IF FOUND THEN v_created:=v_created+1; END IF;
  END IF;
 END LOOP;
 FOR r IN SELECT pt.id,pt.amount,pt.status,pt.created_at FROM public.payment_transactions pt WHERE pt.manager_id=v_manager AND ((pt.status IN('pending','initiating') AND COALESCE(pt.initiated_at,pt.created_at)<now()-interval '60 minutes') OR pt.status='failed' AND COALESCE(pt.updated_at,pt.created_at)>=now()-interval '24 hours' OR pt.status='completed' AND NOT EXISTS(SELECT 1 FROM public.issued_payment_receipts x WHERE x.transaction_id=pt.id) OR pt.status='completed' AND ABS(pt.amount-COALESCE((SELECT SUM(pa.allocated_amount) FROM public.payment_allocations pa WHERE pa.transaction_id=pt.id),0))>0.01) ORDER BY pt.created_at DESC LIMIT 100 LOOP
  INSERT INTO public.operation_work_items(manager_id,source_type,source_id,title,description,href,priority,sla_due_at)
  SELECT v_manager,'payment_exception',r.id,'Resolve payment exception','Payment transaction requires reconciliation, recovery or receipt review.','/billing','critical',now()+interval '4 hours'
  WHERE NOT EXISTS(SELECT 1 FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.source_type='payment_exception' AND w.source_id=r.id AND w.status NOT IN('completed','cancelled')); IF FOUND THEN v_created:=v_created+1; END IF;
 END LOOP;
 RETURN jsonb_build_object('created',v_created,'active',(SELECT count(*) FROM public.operation_work_items w WHERE w.manager_id=v_manager AND w.status IN('open','in_progress')));
END $function$;

CREATE OR REPLACE FUNCTION public.sync_tenant_experience_work_items_atomic(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_manager uuid:=COALESCE(p_manager_id,v_uid);
  v_allowed boolean;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL OR auth.role()<>'authenticated' THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_manage_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN
    RAISE EXCEPTION 'Tenant experience work scope unauthorized' USING ERRCODE='42501';
  END IF;
  v_result:=public.sync_tenant_service_recovery_cases_atomic(v_manager);
  RETURN jsonb_build_object(
    'created',COALESCE((v_result->>'work_created')::integer,0),
    'active',COALESCE((v_result->>'active_recovery_work')::integer,0),
    'canonical_source','tenant_service_recovery'
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_tenant_payment_details(p_tenant_id uuid, p_manager_id uuid, p_property_id uuid DEFAULT NULL::uuid, p_unit_id uuid DEFAULT NULL::uuid, p_monthly_rent numeric DEFAULT NULL::numeric, p_house_deposit numeric DEFAULT NULL::numeric, p_water_deposit numeric DEFAULT NULL::numeric, p_other_charges numeric DEFAULT NULL::numeric, p_other_charges_desc text DEFAULT NULL::text, p_payment_day integer DEFAULT 1, p_paybill text DEFAULT NULL::text, p_account_ref text DEFAULT NULL::text, p_tenancy_type text DEFAULT 'standard'::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.role() != 'service_role' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
    END IF;

    IF p_manager_id != auth.uid() AND NOT public.submanager_allows(p_manager_id, auth.uid(), 'can_record_payments') THEN
      RAISE EXCEPTION 'Unauthorized: Manager mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  UPDATE public.tenants
  SET
    manager_id        = p_manager_id,
    property_id       = COALESCE(p_property_id, property_id),
    unit_id           = COALESCE(p_unit_id, unit_id),
    monthly_rent      = COALESCE(p_monthly_rent, monthly_rent),
    house_deposit     = COALESCE(p_house_deposit, house_deposit),
    water_deposit     = COALESCE(p_water_deposit, water_deposit),
    other_charges     = COALESCE(p_other_charges, other_charges),
    other_charges_desc= COALESCE(p_other_charges_desc, other_charges_desc),
    payment_day       = COALESCE(p_payment_day, payment_day),
    paybill           = COALESCE(p_paybill, paybill),
    account_ref       = COALESCE(p_account_ref, account_ref),
    tenancy_type      = COALESCE(p_tenancy_type, tenancy_type),
    updated_at        = now()
  WHERE id = p_tenant_id AND manager_id = p_manager_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_tenant_service_recovery_cases_atomic(p_manager_id uuid DEFAULT auth.uid())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_manager uuid:=COALESCE(p_manager_id,v_uid);
  v_allowed boolean;
  v_created integer:=0;
  v_work_created integer:=0;
  r record;
  v_case_id uuid;
  v_work_id uuid;
BEGIN
  IF v_uid IS NULL OR auth.role()<>'authenticated' THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  SELECT v_manager=v_uid OR public.submanager_allows(v_manager, v_uid, 'can_manage_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN
    RAISE EXCEPTION 'Tenant service recovery scope unauthorized' USING ERRCODE='42501';
  END IF;

  FOR r IN SELECT * FROM jsonb_array_elements(
    public.get_manager_tenant_experience_intelligence(v_manager)->'actions'
  ) x LOOP
    v_case_id:=NULL;
    SELECT c.id INTO v_case_id
    FROM public.tenant_service_recovery_cases c
    WHERE c.manager_id=v_manager
      AND c.tenant_id=(r.value->>'tenant_id')::uuid
      AND c.driver=COALESCE(r.value->>'driver','manual')
      AND c.status NOT IN ('resolved','closed','cancelled')
    ORDER BY c.opened_at DESC
    LIMIT 1;

    IF v_case_id IS NULL THEN
      INSERT INTO public.tenant_service_recovery_cases(
        manager_id,tenant_id,property_id,unit_id,source_type,driver,priority,owner_user_id,created_by
      )
      SELECT v_manager,(r.value->>'tenant_id')::uuid,t.property_id,t.unit_id,
        CASE COALESCE(r.value->>'driver','manual')
          WHEN 'maintenance' THEN 'maintenance'
          WHEN 'service_rating' THEN 'service_rating'
          WHEN 'communication' THEN 'communication'
          WHEN 'payment_friction' THEN 'payment_friction'
          WHEN 'notice_follow_up' THEN 'notice'
          ELSE 'manual'
        END,
        COALESCE(r.value->>'driver','manual'),
        CASE WHEN COALESCE(r.value->>'priority','medium')='high' THEN 'high' ELSE 'normal' END,
        v_uid,v_uid
      FROM public.tenants t
      WHERE t.id=(r.value->>'tenant_id')::uuid AND t.manager_id=v_manager
      RETURNING id INTO v_case_id;
      IF v_case_id IS NOT NULL THEN v_created:=v_created+1; END IF;
    END IF;

    IF v_case_id IS NOT NULL THEN
      SELECT c.work_item_id INTO v_work_id
      FROM public.tenant_service_recovery_cases c
      WHERE c.id=v_case_id;

      IF v_work_id IS NULL THEN
        -- Retire the older generic tenant-experience work item so one issue has one owner/work record.
        UPDATE public.operation_work_items w
        SET status='cancelled',updated_at=now()
        WHERE w.manager_id=v_manager
          AND w.source_type='tenant_experience'
          AND w.source_id=(r.value->>'tenant_id')::uuid
          AND w.status IN ('open','in_progress');

        INSERT INTO public.operation_work_items(
          manager_id,source_type,source_id,title,description,href,priority,assigned_to,assigned_at
        )
        VALUES(
          v_manager,
          'tenant_service_recovery',
          v_case_id,
          COALESCE(r.value->>'title','Review tenant service recovery'),
          COALESCE(r.value->>'tenant_name','Tenant') ||
            CASE WHEN COALESCE(r.value->>'unit_name','')<>'' THEN ' · '||r.value->>'unit_name' ELSE '' END ||
            ' · Driver: '||COALESCE(r.value->>'driver','service_quality'),
          '/tenants',
          CASE WHEN COALESCE(r.value->>'priority','medium')='high' THEN 'high' ELSE 'normal' END,
          v_uid,now()
        )
        ON CONFLICT DO NOTHING
        RETURNING id INTO v_work_id;

        IF v_work_id IS NOT NULL THEN
          UPDATE public.tenant_service_recovery_cases
          SET work_item_id=v_work_id,updated_at=now()
          WHERE id=v_case_id;
          v_work_created:=v_work_created+1;
        ELSE
          SELECT w.id INTO v_work_id
          FROM public.operation_work_items w
          WHERE w.manager_id=v_manager AND w.source_type='tenant_service_recovery' AND w.source_id=v_case_id
          LIMIT 1;
          IF v_work_id IS NOT NULL THEN
            UPDATE public.tenant_service_recovery_cases SET work_item_id=v_work_id,updated_at=now() WHERE id=v_case_id;
          END IF;
        END IF;
      END IF;
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'created',v_created,
    'work_created',v_work_created,
    'open_cases',(SELECT count(*) FROM public.tenant_service_recovery_cases WHERE manager_id=v_manager AND status IN ('open','contacted','in_progress')),
    'active_recovery_work',(SELECT count(*) FROM public.operation_work_items WHERE manager_id=v_manager AND source_type='tenant_service_recovery' AND status IN ('open','in_progress'))
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.transfer_tenant_management_atomic(p_tenant_id uuid, p_destination_mode text, p_destination_manager_id uuid DEFAULT NULL::uuid, p_destination_landlord_id uuid DEFAULT NULL::uuid, p_property_id uuid DEFAULT NULL::uuid, p_unit_id uuid DEFAULT NULL::uuid, p_unit_number text DEFAULT NULL::text, p_notes text DEFAULT NULL::text)
 RETURNS tenants
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE t public.tenants%ROWTYPE; u public.units%ROWTYPE; dest public.properties%ROWTYPE; uid uuid:=auth.uid(); new_unit uuid:=p_unit_id; old_manager uuid; old_mode text; actor_ok boolean:=false; resolved_mode text:=p_destination_mode; landlord_id uuid;
BEGIN
  IF uid IS NULL OR auth.role()<>'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF resolved_mode NOT IN ('agency','manager','landlord','independent') THEN RAISE EXCEPTION 'Invalid destination mode' USING ERRCODE='22023'; END IF;
  SELECT * INTO t FROM public.tenants WHERE id=p_tenant_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tenant not found' USING ERRCODE='P0002'; END IF;
  old_manager:=t.manager_id; old_mode:=COALESCE(t.management_mode,CASE WHEN t.manager_id IS NOT NULL THEN 'manager' ELSE 'independent' END);
  actor_ok := (EXISTS(SELECT 1 FROM public.user_roles ur WHERE ur.user_id=uid AND ur.role='tenant' AND ur.tenant_id=t.id))
    OR t.manager_id=uid
    OR public.submanager_allows(t.manager_id, uid, 'MANAGER_ONLY')
    OR EXISTS(SELECT 1 FROM public.platform_admins pa WHERE pa.user_id=uid AND NOT pa.suspended AND pa.can_manage_platform_settings);
  IF NOT actor_ok THEN RAISE EXCEPTION 'Tenant not found or unauthorized' USING ERRCODE='42501'; END IF;
  IF EXISTS(SELECT 1 FROM public.user_roles ur WHERE ur.user_id=uid AND ur.role='tenant' AND ur.tenant_id=t.id)
     AND p_destination_mode<>'independent' THEN
    RAISE EXCEPTION 'Tenants cannot directly assign themselves to another managed property; a receiving manager or platform operator must perform the managed transfer' USING ERRCODE='42501';
  END IF;

  IF EXISTS(SELECT 1 FROM public.leases le WHERE le.tenant_id=t.id AND le.status='active' AND le.archived_at IS NULL) THEN
    RAISE EXCEPTION 'Complete or terminate the current lease before changing tenant management' USING ERRCODE='40901';
  END IF;

  IF resolved_mode='independent' THEN
    UPDATE public.tenants SET management_mode='independent',manager_id=NULL,managing_landlord_id=NULL,property_id=NULL,unit_id=NULL,property=NULL,unit=NULL,management_updated_at=now(),updated_at=now() WHERE id=t.id RETURNING * INTO t;
  ELSE
    IF p_property_id IS NULL THEN RAISE EXCEPTION 'Destination property is required' USING ERRCODE='22023'; END IF;
    SELECT * INTO dest FROM public.properties WHERE id=p_property_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Destination property not found' USING ERRCODE='P0002'; END IF;
    IF resolved_mode IN ('manager','agency') THEN
      IF p_destination_manager_id IS NULL OR dest.manager_id IS DISTINCT FROM p_destination_manager_id THEN RAISE EXCEPTION 'Destination manager does not own this property' USING ERRCODE='42501'; END IF;
      IF NOT EXISTS(SELECT 1 FROM public.user_roles ur WHERE ur.user_id=p_destination_manager_id AND ur.role='manager' AND ur.approval_status='approved') THEN RAISE EXCEPTION 'Destination manager is not approved' USING ERRCODE='42501'; END IF;
      IF resolved_mode='agency' AND NOT EXISTS(SELECT 1 FROM public.manager_profiles mp WHERE mp.manager_user_id=p_destination_manager_id AND mp.agency_id IS NOT NULL) THEN RAISE EXCEPTION 'Destination manager is not agency managed' USING ERRCODE='22023'; END IF;
    ELSE
      SELECT pl.landlord_user_id INTO landlord_id FROM public.property_landlords pl WHERE pl.property_id=p_property_id AND pl.landlord_user_id=COALESCE(p_destination_landlord_id,pl.landlord_user_id) AND pl.operating_model='landlord_self_managed' LIMIT 1;
      IF landlord_id IS NULL THEN RAISE EXCEPTION 'Destination property is not configured for direct landlord management' USING ERRCODE='42501'; END IF;
    END IF;
    IF new_unit IS NULL AND NULLIF(trim(p_unit_number),'') IS NOT NULL THEN SELECT id INTO new_unit FROM public.units WHERE property_id=p_property_id AND lower(unit_number)=lower(trim(p_unit_number)) LIMIT 1 FOR UPDATE; END IF;
    IF new_unit IS NOT NULL THEN
      SELECT * INTO u FROM public.units WHERE id=new_unit AND property_id=p_property_id FOR UPDATE;
      IF NOT FOUND OR u.status='inactive' THEN RAISE EXCEPTION 'Destination unit is not available' USING ERRCODE='22023'; END IF;
      IF EXISTS(SELECT 1 FROM public.tenants x WHERE x.id<>t.id AND x.unit_id=u.id AND x.status='active') THEN RAISE EXCEPTION 'Destination unit already has an active tenant' USING ERRCODE='23505'; END IF;
    END IF;
    UPDATE public.tenants SET management_mode=resolved_mode,manager_id=CASE WHEN resolved_mode='landlord' THEN NULL ELSE p_destination_manager_id END,managing_landlord_id=CASE WHEN resolved_mode='landlord' THEN landlord_id ELSE NULL END,property_id=p_property_id,unit_id=new_unit,property=dest.name,unit=CASE WHEN new_unit IS NULL THEN NULL ELSE u.unit_number END,management_started_at=COALESCE(management_started_at,now()),management_updated_at=now(),updated_at=now() WHERE id=t.id RETURNING * INTO t;
  END IF;

  -- Link independent evidence to the same canonical tenant identity; do not delete the records.
  UPDATE public.orphan_tenant_records SET tenant_id=t.id,updated_at=now() WHERE user_id=(SELECT ur.user_id FROM public.user_roles ur WHERE ur.tenant_id=t.id AND ur.role='tenant' LIMIT 1);
  UPDATE public.orphan_payment_entries SET tenant_id=t.id WHERE user_id=(SELECT ur.user_id FROM public.user_roles ur WHERE ur.tenant_id=t.id AND ur.role='tenant' LIMIT 1) AND tenant_id IS NULL;
  UPDATE public.move_condition_photos SET tenant_id=t.id WHERE user_id=(SELECT ur.user_id FROM public.user_roles ur WHERE ur.tenant_id=t.id AND ur.role='tenant' LIMIT 1) AND tenant_id IS NULL;
  UPDATE public.tenant_personal_documents SET tenant_id=t.id WHERE user_id=(SELECT ur.user_id FROM public.user_roles ur WHERE ur.tenant_id=t.id AND ur.role='tenant' LIMIT 1) AND tenant_id IS NULL;
  UPDATE public.tenant_personal_maintenance_logs SET tenant_id=t.id WHERE user_id=(SELECT ur.user_id FROM public.user_roles ur WHERE ur.tenant_id=t.id AND ur.role='tenant' LIMIT 1) AND tenant_id IS NULL;

  INSERT INTO public.tenant_transfer_log(tenant_id,from_manager_id,to_manager_id,transfer_type,transferred_by,notes)
  VALUES(
    t.id, old_manager, t.manager_id,
    CASE
      WHEN old_mode='independent' AND resolved_mode='agency' THEN 'orphan_to_agency'
      WHEN old_mode='independent' AND resolved_mode='manager' THEN 'orphan_to_manager'
      WHEN old_mode='independent' AND resolved_mode='landlord' THEN 'orphan_to_landlord'
      WHEN resolved_mode='independent' AND old_mode='agency' THEN 'agency_to_orphan'
      WHEN resolved_mode='independent' AND old_mode='manager' THEN 'manager_to_orphan'
      WHEN resolved_mode='independent' AND old_mode='landlord' THEN 'landlord_to_orphan'
      WHEN old_mode='agency' AND resolved_mode='manager' THEN 'agency_to_manager'
      WHEN old_mode='manager' AND resolved_mode='agency' THEN 'manager_to_agency'
      WHEN old_mode='agency' AND resolved_mode='landlord' THEN 'agency_to_landlord'
      WHEN old_mode='landlord' AND resolved_mode='agency' THEN 'landlord_to_agency'
      WHEN old_mode='manager' AND resolved_mode='landlord' THEN 'manager_to_landlord'
      WHEN old_mode='landlord' AND resolved_mode='manager' THEN 'landlord_to_manager'
      WHEN old_mode='agency' AND resolved_mode='agency' THEN 'agency_to_agency'
      ELSE 'manager_to_manager'
    END,
    uid,
    format('Management changed from %s to %s. %s',old_mode,resolved_mode,coalesce(nullif(trim(p_notes),''),''))
  );
  INSERT INTO public.tenant_history(tenant_id,action,description) VALUES(t.id,'Management change',format('Tenant record moved from %s to %s. Historical records retained.',old_mode,resolved_mode));
  RETURN t;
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
  SELECT role INTO v_role FROM public.user_roles WHERE user_id=v_uid LIMIT 1;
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

CREATE OR REPLACE FUNCTION public.transition_operation_work_item_atomic(p_item_id uuid, p_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_item public.operation_work_items%ROWTYPE; v_ok boolean;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 IF p_status NOT IN('open','in_progress','completed','cancelled') THEN RAISE EXCEPTION 'Invalid work item status' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_item FROM public.operation_work_items WHERE id=p_item_id FOR UPDATE;
 IF v_item.id IS NULL THEN RAISE EXCEPTION 'Work item not found' USING ERRCODE='P0002'; END IF;
 SELECT v_item.manager_id=v_uid OR public.submanager_allows(v_item.manager_id, v_uid, 'can_manage_maintenance') INTO v_ok;
 IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Work item scope unauthorized' USING ERRCODE='42501'; END IF;
 UPDATE public.operation_work_items SET status=p_status,started_at=CASE WHEN p_status='in_progress' THEN COALESCE(started_at,now()) ELSE started_at END,updated_at=now(),completed_at=CASE WHEN p_status='completed' THEN now() ELSE NULL END,completed_by=CASE WHEN p_status='completed' THEN v_uid ELSE NULL END WHERE id=v_item.id;
 RETURN jsonb_build_object('id',v_item.id,'status',p_status);
END $function$;

CREATE OR REPLACE FUNCTION public.transition_property_amenity_charge_atomic(p_id uuid, p_is_active boolean)
 RETURNS property_amenity_charges
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.property_amenity_charges%ROWTYPE;
BEGIN SELECT a.* INTO v FROM public.property_amenity_charges a JOIN public.properties p ON p.id=a.property_id WHERE a.id=p_id AND (p.manager_id=auth.uid() OR public.submanager_allows(p.manager_id, auth.uid(), 'MANAGER_ONLY')) FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'Amenity charge not found or unauthorized' USING ERRCODE='42501'; END IF; UPDATE public.property_amenity_charges SET is_active=p_is_active,updated_at=now() WHERE id=p_id RETURNING * INTO v; RETURN v; END $function$;

CREATE OR REPLACE FUNCTION public.transition_property_deduction_atomic(p_id uuid, p_is_active boolean)
 RETURNS property_deductions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.property_deductions%ROWTYPE;
BEGIN SELECT d.* INTO v FROM public.property_deductions d JOIN public.properties p ON p.id=d.property_id WHERE d.id=p_id AND (p.manager_id=auth.uid() OR public.submanager_allows(p.manager_id, auth.uid(), 'MANAGER_ONLY')) FOR UPDATE; IF NOT FOUND THEN RAISE EXCEPTION 'Deduction not found or unauthorized' USING ERRCODE='42501'; END IF; UPDATE public.property_deductions SET is_active=p_is_active,updated_at=now() WHERE id=p_id RETURNING * INTO v; RETURN v; END $function$;

CREATE OR REPLACE FUNCTION public.transition_reconciliation_case_atomic(p_case_id uuid, p_target_status text, p_resolution_note text DEFAULT NULL::text, p_evidence_document_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_case public.reconciliation_cases%ROWTYPE; v_ok boolean; v_work public.operation_work_items%ROWTYPE;
BEGIN
  IF v_uid IS NULL OR p_target_status NOT IN ('open','in_progress','resolved','dismissed') THEN RAISE EXCEPTION 'Invalid reconciliation transition' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_case FROM public.reconciliation_cases WHERE id=p_case_id FOR UPDATE;
  IF v_case.id IS NULL THEN RAISE EXCEPTION 'Reconciliation case not found' USING ERRCODE='P0002'; END IF;
  SELECT v_case.manager_id=v_uid OR public.submanager_allows(v_case.manager_id, v_uid, 'can_record_payments') INTO v_ok;
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'Reconciliation scope unauthorized' USING ERRCODE='42501'; END IF;
  UPDATE public.reconciliation_cases SET status=p_target_status,resolved_at=CASE WHEN p_target_status IN ('resolved','dismissed') THEN now() ELSE NULL END,resolved_by=CASE WHEN p_target_status IN ('resolved','dismissed') THEN v_uid ELSE NULL END,resolution_note=CASE WHEN p_resolution_note IS NULL THEN resolution_note ELSE nullif(trim(p_resolution_note),'') END,evidence_document_id=COALESCE(p_evidence_document_id,evidence_document_id),updated_at=now() WHERE id=p_case_id RETURNING * INTO v_case;
  IF v_case.work_item_id IS NOT NULL THEN
    IF p_target_status IN ('resolved','dismissed') THEN
      UPDATE public.operation_work_items SET status='completed',completed_at=now(),completed_by=v_uid,updated_at=now() WHERE id=v_case.work_item_id AND status NOT IN ('completed','cancelled');
    ELSIF p_target_status='in_progress' THEN
      UPDATE public.operation_work_items SET status='in_progress',updated_at=now() WHERE id=v_case.work_item_id AND status='open';
    ELSIF p_target_status='open' THEN
      UPDATE public.operation_work_items SET status='open',completed_at=NULL,completed_by=NULL,updated_at=now() WHERE id=v_case.work_item_id AND status='in_progress';
    END IF;
  END IF;
  RETURN jsonb_build_object('ok',true,'id',v_case.id,'status',v_case.status,'work_item_id',v_case.work_item_id,'evidence_document_id',v_case.evidence_document_id);
END $function$;

CREATE OR REPLACE FUNCTION public.transition_tenant_service_recovery_case_atomic(p_case_id uuid, p_status text, p_resolution_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid:=auth.uid();
  v_case public.tenant_service_recovery_cases%ROWTYPE;
  v_allowed boolean;
  v_work_status text;
BEGIN
  IF v_uid IS NULL OR auth.role()<>'authenticated' THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  IF p_status NOT IN ('open','contacted','in_progress','resolved','closed','cancelled') THEN
    RAISE EXCEPTION 'Invalid recovery status' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_case FROM public.tenant_service_recovery_cases WHERE id=p_case_id FOR UPDATE;
  IF v_case.id IS NULL THEN RAISE EXCEPTION 'Recovery case not found' USING ERRCODE='P0002'; END IF;
  SELECT v_case.manager_id=v_uid OR public.submanager_allows(v_case.manager_id, v_uid, 'can_manage_maintenance') INTO v_allowed;
  IF NOT COALESCE(v_allowed,false) THEN RAISE EXCEPTION 'Recovery case scope unauthorized' USING ERRCODE='42501'; END IF;

  UPDATE public.tenant_service_recovery_cases SET
    status=p_status,
    first_contacted_at=CASE WHEN p_status IN ('contacted','in_progress','resolved','closed') AND first_contacted_at IS NULL THEN now() ELSE first_contacted_at END,
    resolved_at=CASE WHEN p_status='resolved' THEN now() ELSE resolved_at END,
    closed_at=CASE WHEN p_status='closed' THEN now() ELSE closed_at END,
    resolution_note=CASE WHEN p_resolution_note IS NOT NULL THEN NULLIF(trim(p_resolution_note),'') ELSE resolution_note END,
    updated_at=now()
  WHERE id=v_case.id;

  v_work_status:=CASE
    WHEN p_status='in_progress' THEN 'in_progress'
    WHEN p_status IN ('resolved','closed','cancelled') THEN CASE WHEN p_status='cancelled' THEN 'cancelled' ELSE 'completed' END
    WHEN p_status IN ('open','contacted') THEN 'open'
    ELSE NULL
  END;
  IF v_case.work_item_id IS NOT NULL AND v_work_status IS NOT NULL THEN
    UPDATE public.operation_work_items
    SET status=v_work_status,
        started_at=CASE WHEN v_work_status='in_progress' THEN COALESCE(started_at,now()) ELSE started_at END,
        completed_at=CASE WHEN v_work_status='completed' THEN now() ELSE completed_at END,
        completed_by=CASE WHEN v_work_status='completed' THEN v_uid ELSE completed_by END,
        updated_at=now()
    WHERE id=v_case.work_item_id AND manager_id=v_case.manager_id;
  END IF;
  RETURN jsonb_build_object('id',v_case.id,'status',p_status,'work_item_id',v_case.work_item_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_lease_renewal_case_atomic(p_case_id uuid, p_status text, p_follow_up_at timestamp with time zone, p_manager_notes text)
 RETURNS lease_renewal_cases
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v public.lease_renewal_cases%ROWTYPE; uid uuid:=auth.uid();
BEGIN
  IF p_status NOT IN ('draft','sent','negotiating','accepted','declined','notice_to_vacate','withdrawn') THEN RAISE EXCEPTION 'Invalid renewal status' USING ERRCODE='22023'; END IF;
  SELECT * INTO v FROM public.lease_renewal_cases WHERE id=p_case_id FOR UPDATE;
  IF NOT FOUND OR NOT (v.manager_id=uid OR public.submanager_allows(v.manager_id, uid, 'can_edit_tenants')) THEN RAISE EXCEPTION 'Renewal case not found or unauthorized' USING ERRCODE='42501'; END IF;
  UPDATE public.lease_renewal_cases SET status=p_status,follow_up_at=p_follow_up_at,manager_notes=COALESCE(NULLIF(trim(p_manager_notes),''),manager_notes),updated_at=now() WHERE id=v.id RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.update_tenant_profile_atomic(p_tenant_id uuid, p_payload jsonb)
 RETURNS tenants
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v public.tenants%ROWTYPE; v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL OR auth.role() <> 'authenticated' THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  SELECT t.* INTO v FROM public.tenants t WHERE t.id=p_tenant_id
    AND (t.manager_id=v_uid OR public.submanager_allows(t.manager_id, v_uid, 'can_edit_tenants') OR EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.tenant_id=t.id AND ur.user_id=v_uid AND ur.role='tenant'))
    FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tenant not found or unauthorized' USING ERRCODE='42501'; END IF;
  IF coalesce(p_payload->>'id_type',coalesce(v.id_type,'national_id')) NOT IN ('national_id','passport','alien_id','driving_license') THEN RAISE EXCEPTION 'Invalid ID type' USING ERRCODE='22023'; END IF;
  IF coalesce(p_payload->>'risk_flag',coalesce(v.risk_flag,'clear')) NOT IN ('clear','caution','blacklisted') THEN RAISE EXCEPTION 'Invalid risk flag' USING ERRCODE='22023'; END IF;
  IF coalesce((p_payload->>'adults_count')::int,coalesce(v.adults_count,1)) < 1 OR coalesce((p_payload->>'children_count')::int,coalesce(v.children_count,0)) < 0 THEN RAISE EXCEPTION 'Invalid occupant counts' USING ERRCODE='22023'; END IF;
  UPDATE public.tenants SET
    name=coalesce(nullif(trim(p_payload->>'name'),''),v.name), phone=coalesce(p_payload->>'phone',v.phone), email=coalesce(nullif(trim(p_payload->>'email'),''),v.email),
    national_id=p_payload->>'national_id', id_type=coalesce(p_payload->>'id_type',v.id_type),
    date_of_birth=nullif(p_payload->>'date_of_birth','')::date, gender=p_payload->>'gender', nationality=p_payload->>'nationality',
    employment_status=p_payload->>'employment_status', employer_name=p_payload->>'employer_name', employer_phone=p_payload->>'employer_phone',
    employer_address=p_payload->>'employer_address', occupation=p_payload->>'occupation', monthly_income=nullif(p_payload->>'monthly_income','')::numeric,
    emergency_contact_name=p_payload->>'emergency_contact_name', emergency_contact_phone=p_payload->>'emergency_contact_phone', emergency_contact_relationship=p_payload->>'emergency_contact_relationship',
    previous_landlord_name=p_payload->>'previous_landlord_name', previous_landlord_phone=p_payload->>'previous_landlord_phone', previous_address=p_payload->>'previous_address',
    risk_flag=coalesce(p_payload->>'risk_flag',v.risk_flag), risk_reason=p_payload->>'risk_reason',
    adults_count=coalesce((p_payload->>'adults_count')::int,v.adults_count,1), children_count=coalesce((p_payload->>'children_count')::int,v.children_count,0),
    photo_url=coalesce(p_payload->>'photo_url',v.photo_url), updated_at=now()
  WHERE id=v.id RETURNING * INTO v;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.upsert_business_continuity_plan_atomic(p_manager_id uuid, p_plan_id uuid DEFAULT NULL::uuid, p_property_id uuid DEFAULT NULL::uuid, p_plan_name text DEFAULT NULL::text, p_critical_processes text DEFAULT NULL::text, p_rto_minutes integer DEFAULT NULL::integer, p_rpo_minutes integer DEFAULT NULL::integer, p_accountable_owner_id uuid DEFAULT NULL::uuid, p_status text DEFAULT 'draft'::text, p_review_due_on date DEFAULT NULL::date, p_evidence_document_id uuid DEFAULT NULL::uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_id uuid;
BEGIN
  IF auth.uid() IS NULL OR auth.role() <> 'authenticated' OR NOT public.can_manage_property_scope(p_manager_id) THEN
    RAISE EXCEPTION 'Manager scope required' USING ERRCODE='42501';
  END IF;
  IF p_plan_name IS NULL OR btrim(p_plan_name) = '' OR p_critical_processes IS NULL OR btrim(p_critical_processes) = '' THEN
    RAISE EXCEPTION 'Plan name and critical processes are required' USING ERRCODE='22023';
  END IF;
  IF p_rto_minutes IS NULL OR p_rto_minutes <= 0 OR p_rpo_minutes IS NULL OR p_rpo_minutes < 0 THEN
    RAISE EXCEPTION 'RTO/RPO values are invalid' USING ERRCODE='22023';
  END IF;
  IF p_status NOT IN ('draft','active','retired') THEN
    RAISE EXCEPTION 'Invalid continuity plan status' USING ERRCODE='22023';
  END IF;
  IF p_property_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.properties p
    WHERE p.id = p_property_id AND p.manager_id = p_manager_id
  ) THEN
    RAISE EXCEPTION 'Property outside manager scope' USING ERRCODE='42501';
  END IF;
  IF p_accountable_owner_id IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_accountable_owner_id) THEN
    RAISE EXCEPTION 'Accountable owner is required' USING ERRCODE='22023';
  END IF;
  IF p_accountable_owner_id <> p_manager_id AND NOT public.submanager_allows(p_manager_id, p_accountable_owner_id, 'MANAGER_ONLY') THEN
    RAISE EXCEPTION 'Accountable owner outside manager scope' USING ERRCODE='42501';
  END IF;
  IF p_evidence_document_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.landlord_documents d
    WHERE d.id = p_evidence_document_id
      AND d.manager_id = p_manager_id
  ) THEN
    RAISE EXCEPTION 'Evidence document outside manager scope' USING ERRCODE='42501';
  END IF;

  IF p_plan_id IS NULL THEN
    INSERT INTO public.business_continuity_plans (
      manager_id, property_id, plan_name, critical_processes, rto_minutes, rpo_minutes,
      accountable_owner_id, status, review_due_on, evidence_document_id, notes, created_by
    ) VALUES (
      p_manager_id, p_property_id, btrim(p_plan_name), btrim(p_critical_processes), p_rto_minutes, p_rpo_minutes,
      p_accountable_owner_id, p_status, p_review_due_on, p_evidence_document_id, NULLIF(btrim(p_notes), ''), auth.uid()
    ) RETURNING id INTO v_id;
  ELSE
    UPDATE public.business_continuity_plans
       SET property_id = p_property_id,
           plan_name = btrim(p_plan_name),
           critical_processes = btrim(p_critical_processes),
           rto_minutes = p_rto_minutes,
           rpo_minutes = p_rpo_minutes,
           accountable_owner_id = p_accountable_owner_id,
           status = p_status,
           review_due_on = p_review_due_on,
           evidence_document_id = p_evidence_document_id,
           notes = NULLIF(btrim(p_notes), ''),
           updated_at = now()
     WHERE id = p_plan_id AND manager_id = p_manager_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Continuity plan not found in manager scope' USING ERRCODE='42501'; END IF;
    v_id := p_plan_id;
  END IF;
  RETURN v_id;
END;
$function$;

-- manager lookups for sub-managers now require the matching permission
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

  SELECT role INTO v_role FROM public.user_roles WHERE user_id=v_uid LIMIT 1;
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
  SELECT role INTO v_role FROM public.user_roles WHERE user_id=v_uid LIMIT 1;
  IF v_role='submanager' THEN SELECT manager_id INTO v_manager FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'can_record_payments') LIMIT 1; ELSE v_manager:=v_uid; END IF;
  IF v_role NOT IN ('manager','submanager','webhost') OR (v_role<>'webhost' AND v_tenant.manager_id IS DISTINCT FROM v_manager) THEN
    RAISE EXCEPTION 'Unauthorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.disputes
    SET status=p_status,resolution_note=NULLIF(trim(p_resolution_note),''),resolved_by=v_uid,resolved_at=now()
    WHERE id=v_d.id;
  RETURN jsonb_build_object('id',v_d.id,'status',p_status);
END $function$;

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
    IF v_role='submanager' THEN SELECT manager_id INTO v_manager FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'MANAGER_ONLY') LIMIT 1; ELSE v_manager:=v_uid; END IF;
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

  SELECT role INTO v_role FROM public.user_roles WHERE user_id = v_uid LIMIT 1;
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

CREATE OR REPLACE FUNCTION public.transition_lease_atomic(p_lease_id uuid, p_target_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_lease public.leases%ROWTYPE;
  v_tenant public.tenants%ROWTYPE;
  v_unit public.units%ROWTYPE;
  v_property public.properties%ROWTYPE;
  v_manager uuid;
  v_other_active uuid;
  v_other_tenancy uuid;
  v_tenancy_id uuid;
BEGIN
  IF auth.role() NOT IN ('authenticated', 'service_role') THEN
    RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
  END IF;

  IF p_target_status NOT IN ('draft', 'pending', 'active', 'expired', 'terminated') THEN
    RAISE EXCEPTION 'Invalid lease status' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_lease
  FROM public.leases
  WHERE id = p_lease_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Lease not found' USING ERRCODE = 'P0002';
  END IF;

  IF auth.role() = 'service_role' THEN
    v_manager := v_lease.manager_id;
  ELSE
    SELECT CASE
      WHEN EXISTS (
        SELECT 1 FROM public.user_roles
        WHERE user_id = v_uid AND role = 'manager'
      ) THEN v_uid
      ELSE (
        SELECT ms.manager_id
        FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'can_edit_tenants') LIMIT 1
      )
    END INTO v_manager;

    IF v_manager IS NULL OR v_lease.manager_id IS DISTINCT FROM v_manager THEN
      RAISE EXCEPTION 'Unauthorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_lease.status = p_target_status THEN
    RETURN jsonb_build_object('id', v_lease.id, 'status', v_lease.status, 'idempotent', true);
  END IF;

  SELECT * INTO v_property
  FROM public.properties
  WHERE id = v_lease.property_id
  FOR UPDATE;

  IF NOT FOUND OR v_property.manager_id IS DISTINCT FROM v_manager THEN
    RAISE EXCEPTION 'Lease property is outside manager scope' USING ERRCODE = '42501';
  END IF;

  IF v_lease.tenant_id IS NOT NULL THEN
    SELECT * INTO v_tenant
    FROM public.tenants
    WHERE id = v_lease.tenant_id
    FOR UPDATE;

    IF NOT FOUND OR v_tenant.manager_id IS DISTINCT FROM v_manager
       OR v_tenant.property_id IS DISTINCT FROM v_lease.property_id THEN
      RAISE EXCEPTION 'Lease tenant is outside property scope' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_lease.unit_id IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(v_lease.unit_id::text, 20260904));

    SELECT * INTO v_unit
    FROM public.units
    WHERE id = v_lease.unit_id
      AND property_id = v_lease.property_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Lease unit does not belong to lease property' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_target_status = 'active' THEN
    IF v_lease.tenant_id IS NULL OR v_lease.property_id IS NULL OR v_lease.unit_id IS NULL THEN
      RAISE EXCEPTION 'An active lease requires tenant, property and unit' USING ERRCODE = '22023';
    END IF;

    IF v_unit.status = 'inactive' THEN
      RAISE EXCEPTION 'Inactive unit cannot be occupied' USING ERRCODE = '55000';
    END IF;

    SELECT id INTO v_other_active
    FROM public.leases
    WHERE unit_id = v_lease.unit_id
      AND id <> v_lease.id
      AND status = 'active'
      AND archived_at IS NULL
    LIMIT 1
    FOR UPDATE;

    IF v_other_active IS NOT NULL THEN
      RAISE EXCEPTION 'Unit already has another active lease' USING ERRCODE = '23505';
    END IF;

    SELECT id INTO v_other_tenancy
    FROM public.unit_tenancy_history
    WHERE unit_id = v_lease.unit_id
      AND status = 'active'
      AND tenant_id <> v_lease.tenant_id
    LIMIT 1
    FOR UPDATE;

    IF v_other_tenancy IS NOT NULL THEN
      RAISE EXCEPTION 'Unit already has another active tenancy' USING ERRCODE = '23505';
    END IF;

    SELECT id INTO v_other_active
    FROM public.leases
    WHERE tenant_id = v_lease.tenant_id
      AND id <> v_lease.id
      AND status = 'active'
      AND archived_at IS NULL
    LIMIT 1
    FOR UPDATE;

    IF v_other_active IS NOT NULL THEN
      RAISE EXCEPTION 'Tenant already has another active lease' USING ERRCODE = '23505';
    END IF;

    SELECT id INTO v_tenancy_id
    FROM public.unit_tenancy_history
    WHERE unit_id = v_lease.unit_id
      AND tenant_id = v_lease.tenant_id
      AND status = 'active'
    LIMIT 1
    FOR UPDATE;

    IF v_tenancy_id IS NULL THEN
      INSERT INTO public.unit_tenancy_history (
        unit_id, property_id, manager_id, tenant_id,
        tenant_name, tenant_email, tenant_phone,
        move_in_date, monthly_rent, deposit_paid, status
      ) VALUES (
        v_lease.unit_id, v_lease.property_id, v_manager, v_lease.tenant_id,
        v_tenant.name, v_tenant.email, v_tenant.phone,
        v_lease.start_date, v_lease.monthly_rent, COALESCE(v_lease.deposit, 0), 'active'
      )
      RETURNING id INTO v_tenancy_id;
    ELSE
      UPDATE public.unit_tenancy_history
      SET property_id = v_lease.property_id,
          manager_id = v_manager,
          tenant_name = v_tenant.name,
          tenant_email = v_tenant.email,
          tenant_phone = v_tenant.phone,
          move_in_date = v_lease.start_date,
          monthly_rent = v_lease.monthly_rent,
          deposit_paid = COALESCE(v_lease.deposit, deposit_paid, 0),
          move_out_date = NULL,
          archived_at = NULL,
          archived_by = NULL,
          updated_at = now()
      WHERE id = v_tenancy_id;
    END IF;

    UPDATE public.leases
    SET status = 'active', archived_at = NULL, archived_by = NULL, updated_at = now()
    WHERE id = v_lease.id;

    UPDATE public.tenants
    SET status = 'active',
        property_id = v_lease.property_id,
        property = v_property.name,
        unit_id = v_lease.unit_id,
        unit = v_unit.unit_number,
        monthly_rent = v_lease.monthly_rent,
        move_in_date = v_lease.start_date,
        updated_at = now()
    WHERE id = v_lease.tenant_id;

    UPDATE public.units
    SET status = 'occupied', monthly_rent = v_lease.monthly_rent, updated_at = now()
    WHERE id = v_lease.unit_id;

    INSERT INTO public.unit_activity_log (
      unit_id, property_id, tenancy_id, tenant_id, triggered_by, triggered_by_role,
      event_type, title, description, reference_id, reference_type
    ) VALUES (
      v_lease.unit_id, v_lease.property_id, v_tenancy_id, v_lease.tenant_id, v_uid,
      CASE WHEN auth.role() = 'service_role' THEN 'system' ELSE 'manager' END,
      'lease_created', 'Lease activated',
      'Lease activated and tenancy opened; unit marked occupied.',
      v_lease.id, 'lease'
    );
  ELSE
    UPDATE public.leases
    SET status = p_target_status,
        moved_out_at = CASE WHEN p_target_status IN ('terminated', 'expired') THEN COALESCE(moved_out_at, now()) ELSE moved_out_at END,
        archived_at = CASE WHEN p_target_status IN ('terminated', 'expired') THEN COALESCE(archived_at, now()) ELSE archived_at END,
        archived_by = CASE WHEN p_target_status IN ('terminated', 'expired') THEN COALESCE(archived_by, v_uid) ELSE archived_by END,
        end_reason = CASE WHEN p_target_status = 'terminated' THEN COALESCE(end_reason, 'terminated')
                          WHEN p_target_status = 'expired' THEN COALESCE(end_reason, 'expired')
                          ELSE end_reason END,
        updated_at = now()
    WHERE id = v_lease.id;

    IF p_target_status IN ('terminated', 'expired') AND v_lease.unit_id IS NOT NULL THEN
      UPDATE public.unit_tenancy_history
      SET status = 'archived',
          move_out_date = COALESCE(move_out_date, CASE WHEN p_target_status = 'expired' THEN v_lease.end_date ELSE CURRENT_DATE END),
          archived_at = COALESCE(archived_at, now()),
          archived_by = COALESCE(archived_by, v_uid),
          updated_at = now()
      WHERE unit_id = v_lease.unit_id
        AND tenant_id = v_lease.tenant_id
        AND status = 'active';

      IF NOT EXISTS (
        SELECT 1 FROM public.leases
        WHERE tenant_id = v_lease.tenant_id
          AND id <> v_lease.id
          AND status = 'active'
          AND archived_at IS NULL
      ) THEN
        UPDATE public.tenants
        SET status = 'inactive',
            move_out_date = CASE WHEN p_target_status = 'expired' THEN v_lease.end_date ELSE CURRENT_DATE END,
            updated_at = now()
        WHERE id = v_lease.tenant_id;
      END IF;

      IF NOT EXISTS (
        SELECT 1 FROM public.leases
        WHERE unit_id = v_lease.unit_id
          AND id <> v_lease.id
          AND status = 'active'
          AND archived_at IS NULL
      ) THEN
        UPDATE public.units
        SET status = 'vacant', updated_at = now()
        WHERE id = v_lease.unit_id;
      END IF;

      INSERT INTO public.unit_activity_log (
        unit_id, property_id, tenant_id, triggered_by, triggered_by_role,
        event_type, title, description, reference_id, reference_type
      ) VALUES (
        v_lease.unit_id, v_lease.property_id, v_lease.tenant_id, v_uid,
        CASE WHEN auth.role() = 'service_role' THEN 'system' ELSE 'manager' END,
        CASE WHEN p_target_status = 'expired' THEN 'lease_expired' ELSE 'lease_terminated' END,
        CASE WHEN p_target_status = 'expired' THEN 'Lease expired' ELSE 'Lease terminated' END,
        'Lease closed and tenancy/unit state reconciled.', v_lease.id, 'lease'
      );
    END IF;
  END IF;

  PERFORM public.refresh_property_occupancy_atomic(v_lease.property_id);

  RETURN jsonb_build_object(
    'id', v_lease.id,
    'status', p_target_status,
    'tenancy_id', v_tenancy_id,
    'idempotent', false
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.audit_financial_integrity()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_manager uuid;
  v_result jsonb;
BEGIN
  IF auth.role() = 'service_role' THEN
    v_manager := NULL;
  ELSE
    SELECT CASE WHEN EXISTS(SELECT 1 FROM public.user_roles WHERE user_id=v_uid AND role='manager') THEN v_uid ELSE (
      SELECT manager_id FROM public.manager_submanagers ms2 WHERE ms2.submanager_user_id=v_uid AND public.submanager_allows(ms2.manager_id, ms2.submanager_user_id, 'can_view_invoices') LIMIT 1) END INTO v_manager;
    IF v_manager IS NULL THEN RAISE EXCEPTION 'Manager scope required' USING ERRCODE='42501'; END IF;
  END IF;

  SELECT jsonb_build_object(
    'invoice_balance_mismatches', COALESCE((SELECT COUNT(*) FROM public.invoices i WHERE (v_manager IS NULL OR i.manager_id=v_manager) AND i.status NOT IN ('cancelled','refunded') AND round(COALESCE(i.balance_due,0),2) <> round(GREATEST(COALESCE(i.amount,0)-COALESCE(i.paid_amount,0),0),2)),0),
    'allocation_over_invoice', COALESCE((SELECT COUNT(*) FROM (SELECT pa.invoice_id, SUM(pa.allocated_amount) allocated, MAX(COALESCE(i.amount,0)) amount FROM public.payment_allocations pa JOIN public.invoices i ON i.id=pa.invoice_id WHERE (v_manager IS NULL OR pa.manager_id=v_manager) GROUP BY pa.invoice_id HAVING SUM(pa.allocated_amount) > MAX(COALESCE(i.amount,0)) + 0.01) x),0),
    'completed_payments_with_negative_amount', COALESCE((SELECT COUNT(*) FROM public.payment_transactions WHERE (v_manager IS NULL OR manager_id=v_manager) AND status='completed' AND amount <= 0),0),
    'credit_ledger_negative_running_balance', COALESCE((SELECT COUNT(*) FROM public.tenant_credit_ledger WHERE (v_manager IS NULL OR manager_id=v_manager) AND balance_after < 0),0),
    'status', CASE WHEN (
      COALESCE((SELECT COUNT(*) FROM public.invoices i WHERE (v_manager IS NULL OR i.manager_id=v_manager) AND i.status NOT IN ('cancelled','refunded') AND round(COALESCE(i.balance_due,0),2) <> round(GREATEST(COALESCE(i.amount,0)-COALESCE(i.paid_amount,0),0),2)),0)
      + COALESCE((SELECT COUNT(*) FROM public.payment_transactions WHERE (v_manager IS NULL OR manager_id=v_manager) AND status='completed' AND amount <= 0),0)
    ) = 0 THEN 'PASS' ELSE 'REVIEW' END
  ) INTO v_result;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_payment_with_installment_atomic(p_tenant_id uuid, p_manager_id uuid, p_amount numeric, p_payment_method text, p_payment_date date, p_reference text, p_invoice_id uuid DEFAULT NULL::uuid, p_recorded_by uuid DEFAULT NULL::uuid, p_notes text DEFAULT NULL::text, p_instalment_count integer DEFAULT NULL::integer, p_is_installment boolean DEFAULT false, p_payer_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_user_role text;
  v_effective_manager uuid;
  v_property_id uuid;
  v_invoice_manager uuid;
  v_invoice_tenant uuid;
  v_total_owed numeric := 0;
  v_instalment_amount numeric;
  v_start_date date := COALESCE(p_payment_date, CURRENT_DATE);
  v_next_due_date date := COALESCE(p_payment_date, CURRENT_DATE) + 30;
  v_payment_result jsonb;
  v_payer public.payment_payers%ROWTYPE;
  v_tx_id uuid;
  v_row record;
BEGIN
  IF auth.role() <> 'authenticated' OR v_user_id IS NULL THEN
    RAISE EXCEPTION 'Unauthenticated caller' USING ERRCODE = '28000';
  END IF;

  IF p_tenant_id IS NULL OR p_manager_id IS NULL OR p_amount IS NULL OR p_amount <= 0
     OR NULLIF(trim(COALESCE(p_reference, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid payment request' USING ERRCODE = '22023';
  END IF;

  SELECT ur.role::text
    INTO v_user_role
  FROM public.user_roles ur
  WHERE ur.user_id = v_user_id
    AND ur.role IN ('manager', 'submanager')
  LIMIT 1;

  IF v_user_role IS NULL THEN
    RAISE EXCEPTION 'Manager or submanager role required' USING ERRCODE = '42501';
  END IF;

  IF v_user_role = 'manager' THEN
    IF v_user_id <> p_manager_id THEN
      RAISE EXCEPTION 'Manager scope mismatch' USING ERRCODE = '42501';
    END IF;
    v_effective_manager := v_user_id;
  ELSE
    SELECT ms.manager_id
      INTO v_effective_manager
    FROM public.manager_submanagers ms
    WHERE ms.submanager_user_id = v_user_id
      AND ms.manager_id = p_manager_id
      AND public.submanager_allows(ms.manager_id, ms.submanager_user_id, 'can_record_payments')
    LIMIT 1;

    IF v_effective_manager IS NULL THEN
      RAISE EXCEPTION 'Submanager is not assigned to this manager' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT t.manager_id, t.property_id
    INTO v_invoice_manager, v_property_id
  FROM public.tenants t
  WHERE t.id = p_tenant_id
  FOR UPDATE;

  IF v_invoice_manager IS NULL OR v_invoice_manager <> v_effective_manager THEN
    RAISE EXCEPTION 'Tenant is outside your managed portfolio' USING ERRCODE = '42501';
  END IF;

  IF v_user_role = 'submanager'
     AND EXISTS (
       SELECT 1
       FROM public.submanager_permissions sp
       WHERE sp.submanager_user_id = v_user_id
         AND sp.restrict_to_assigned_properties = true
     )
     AND NOT EXISTS (
       SELECT 1
       FROM public.submanager_property_assignments spa
       WHERE spa.submanager_user_id = v_user_id
         AND spa.property_id = v_property_id
     ) THEN
    RAISE EXCEPTION 'Tenant is outside your assigned properties' USING ERRCODE = '42501';
  END IF;

  IF p_invoice_id IS NOT NULL THEN
    SELECT i.manager_id, i.tenant_id
      INTO v_invoice_manager, v_invoice_tenant
    FROM public.invoices i
    WHERE i.id = p_invoice_id
    FOR UPDATE;

    IF v_invoice_tenant IS NULL OR v_invoice_tenant <> p_tenant_id
       OR v_invoice_manager <> v_effective_manager THEN
      RAISE EXCEPTION 'Invoice is outside your managed portfolio' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- A payer named on a manual payment must be this tenant's own, active, in-date payer record.
  IF p_payer_id IS NOT NULL THEN
    SELECT * INTO v_payer FROM public.payment_payers WHERE id = p_payer_id;
    IF v_payer.id IS NULL OR v_payer.tenant_id <> p_tenant_id
       OR (v_payer.manager_id IS NOT NULL AND v_payer.manager_id <> v_effective_manager) THEN
      RAISE EXCEPTION 'Payer is not registered for this tenant' USING ERRCODE = '42501';
    END IF;
    IF NOT v_payer.is_active OR (v_payer.end_date IS NOT NULL AND v_payer.end_date < COALESCE(p_payment_date, CURRENT_DATE)) THEN
      RAISE EXCEPTION 'Payer is no longer active for this tenant' USING ERRCODE = '55000';
    END IF;
  END IF;

  IF p_is_installment AND COALESCE(p_instalment_count, 0) > 1 THEN
    SELECT COALESCE(SUM(COALESCE(i.balance_due, i.amount)), 0)
      INTO v_total_owed
    FROM public.invoices i
    WHERE i.tenant_id = p_tenant_id
      AND i.status IN ('pending', 'overdue', 'partially_paid');

    v_instalment_amount := CEIL(v_total_owed / p_instalment_count);

    INSERT INTO public.arrears_schedule (
      tenant_id, manager_id, invoice_id, total_owed, instalment_count,
      instalment_amount, status, start_date, next_due_date, notes, payment_reference
    ) VALUES (
      p_tenant_id, v_effective_manager, p_invoice_id, v_total_owed,
      p_instalment_count, v_instalment_amount, 'active', v_start_date,
      v_next_due_date,
      COALESCE(p_notes, 'Installment plan: ' || p_instalment_count || ' payments of ' || v_instalment_amount),
      p_reference
    )
    ON CONFLICT (tenant_id, payment_reference) WHERE payment_reference IS NOT NULL
    DO NOTHING;

    IF p_invoice_id IS NOT NULL THEN
      UPDATE public.invoices
      SET installment_plan = true
      WHERE id = p_invoice_id
        AND tenant_id = p_tenant_id
        AND manager_id = v_effective_manager;
    END IF;
  END IF;

  v_payment_result := public.process_payment_atomic(
    p_tenant_id,
    v_effective_manager,
    p_amount,
    p_payment_method,
    COALESCE(p_payment_date, CURRENT_DATE),
    p_reference,
    p_invoice_id,
    NULL,
    NULL,
    v_property_id,
    NULL,
    NULL,
    COALESCE(p_recorded_by, v_user_id),
    p_notes,
    NULL
  );

  -- Attribute the payment to the payer, atomically with the payment itself.
  IF p_payer_id IS NOT NULL AND v_payer.payer_type <> 'self' THEN
    v_tx_id := NULLIF(v_payment_result->>'transaction_id', '')::uuid;
    IF v_tx_id IS NOT NULL THEN
      UPDATE public.payment_transactions
      SET paid_by_payer_id = v_payer.id,
          payer_type       = v_payer.payer_type,
          payer_name       = COALESCE(NULLIF(v_payer.payer_organisation, ''), NULLIF(v_payer.payer_name, ''))
      WHERE id = v_tx_id;
    END IF;
  END IF;

  -- Enforce the payer's agreed share. Checked AFTER allocation so it is exact however the payment
  -- was spread (oldest-first or a chosen invoice); the exception rolls back the whole payment.
  IF p_payer_id IS NOT NULL AND v_payer.payer_type <> 'self'
     AND (v_payer.pays_amount IS NOT NULL OR v_payer.pays_percentage IS NOT NULL)
     AND v_tx_id IS NOT NULL THEN
    FOR v_row IN
      SELECT i.id, i.invoice_number,
             public.payer_invoice_share(v_payer.id, i.id) AS share,
             public.payer_invoice_paid(v_payer.id, i.id)  AS paid_total,
             COALESCE((SELECT sum(pa.allocated_amount) FROM public.payment_allocations pa
                       WHERE pa.transaction_id = v_tx_id AND pa.invoice_id = i.id), 0) AS this_payment
      FROM public.invoices i
      WHERE i.id IN (SELECT pa.invoice_id FROM public.payment_allocations pa WHERE pa.transaction_id = v_tx_id)
    LOOP
      IF v_row.share IS NOT NULL AND v_row.paid_total > v_row.share + 0.005 THEN
        RAISE EXCEPTION 'Payment exceeds % agreed share of invoice % (share %, already paid by them %, this payment adds %). Lower the amount, choose the invoice, or update the payer''s share.',
          COALESCE(NULLIF(v_payer.payer_organisation, ''), NULLIF(v_payer.payer_name, ''), 'the payer''s'),
          COALESCE(v_row.invoice_number, v_row.id::text),
          to_char(v_row.share, 'FM999G999G990D00'),
          to_char(v_row.paid_total - v_row.this_payment, 'FM999G999G990D00'),
          to_char(v_row.this_payment, 'FM999G999G990D00')
          USING ERRCODE = '23514';
      END IF;
    END LOOP;
  END IF;

  RETURN v_payment_result || jsonb_build_object(
    'installment_plan_created',
    (p_is_installment AND COALESCE(p_instalment_count, 0) > 1)
  );
END;
$function$;
-- 048 (policies): RLS sub-manager branches require the matching permission.
-- lease_renewal_cases previously compared ms.manager_id = ms.manager_id (always true),
-- letting any sub-manager of any manager read/update every renewal case.

ALTER POLICY "payer_unit_links_owner_read" ON payer_unit_links USING ((EXISTS ( SELECT 1
   FROM payment_parties pp
  WHERE ((pp.id = payer_unit_links.payer_party_id) AND ((pp.user_id = auth.uid()) OR (pp.manager_id = auth.uid()) OR public.submanager_allows(pp.manager_id, auth.uid(), 'can_view_invoices'))))));

ALTER POLICY "payment_parties_owner_read" ON payment_parties USING (((user_id = auth.uid()) OR (manager_id = auth.uid()) OR public.submanager_allows(payment_parties.manager_id, auth.uid(), 'can_view_invoices')));

ALTER POLICY "issued_receipts_manager_read" ON issued_payment_receipts USING ((EXISTS ( SELECT 1
   FROM payment_transactions pt
  WHERE ((pt.id = issued_payment_receipts.transaction_id) AND ((pt.manager_id = auth.uid()) OR public.submanager_allows(pt.manager_id, auth.uid(), 'can_view_invoices'))))));

ALTER POLICY "pca_management_read" ON payment_collection_accounts USING (((manager_id = auth.uid()) OR ((property_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM properties p
  WHERE ((p.id = payment_collection_accounts.property_id) AND ((p.manager_id = auth.uid()) OR public.submanager_allows(p.manager_id, auth.uid(), 'can_view_invoices')))))) OR ((property_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM property_landlords pl
  WHERE ((pl.property_id = payment_collection_accounts.property_id) AND (pl.landlord_user_id = auth.uid()))))) OR ((agency_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM agency_members am
  WHERE ((am.agency_id = payment_collection_accounts.agency_id) AND (am.member_user_id = auth.uid()) AND am.is_active))))));

ALTER POLICY "operation_work_items_manager_select" ON operation_work_items USING (((manager_id = ( SELECT auth.uid() AS uid)) OR public.submanager_allows(operation_work_items.manager_id, auth.uid(), 'can_view_maintenance')));

ALTER POLICY "collection_recovery_cases_manager_select" ON collection_recovery_cases USING (((manager_id = ( SELECT auth.uid() AS uid)) OR public.submanager_allows(collection_recovery_cases.manager_id, auth.uid(), 'can_view_invoices')));

ALTER POLICY "collection_recovery_communications_manager_select" ON collection_recovery_communications USING (((manager_id = ( SELECT auth.uid() AS uid)) OR public.submanager_allows(collection_recovery_communications.manager_id, auth.uid(), 'can_view_invoices')));

ALTER POLICY "lease_renewal_cases_manager_select" ON lease_renewal_cases USING (((manager_id = auth.uid()) OR public.submanager_allows(lease_renewal_cases.manager_id, auth.uid(), 'can_view_leases')));

ALTER POLICY "lease_renewal_cases_manager_update" ON lease_renewal_cases USING (((manager_id = auth.uid()) OR public.submanager_allows(lease_renewal_cases.manager_id, auth.uid(), 'can_edit_tenants'))) WITH CHECK (((manager_id = auth.uid()) OR public.submanager_allows(lease_renewal_cases.manager_id, auth.uid(), 'can_edit_tenants')));

ALTER POLICY "tenant_service_recovery_cases_select" ON tenant_service_recovery_cases USING (((manager_id = ( SELECT auth.uid() AS uid)) OR public.submanager_allows(tenant_service_recovery_cases.manager_id, auth.uid(), 'can_view_maintenance')));

ALTER POLICY "tenant_service_recovery_comms_select" ON tenant_service_recovery_communications USING (((manager_id = ( SELECT auth.uid() AS uid)) OR public.submanager_allows(tenant_service_recovery_communications.manager_id, auth.uid(), 'can_view_maintenance')));

ALTER POLICY "billing_due_configurations_all" ON billing_due_configurations USING (((manager_user_id = auth.uid()) OR (landlord_user_id = auth.uid()) OR public.submanager_allows(billing_due_configurations.manager_user_id, auth.uid(), 'can_create_invoices') OR ((property_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM properties pr
  WHERE ((pr.id = billing_due_configurations.property_id) AND ((pr.manager_id = auth.uid()) OR public.submanager_allows(pr.manager_id, auth.uid(), 'can_create_invoices') OR (EXISTS ( SELECT 1
           FROM property_landlords pl
          WHERE ((pl.property_id = pr.id) AND (pl.landlord_user_id = auth.uid()))))))))) OR ((lease_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (leases l
     JOIN properties pr2 ON ((pr2.id = l.property_id)))
  WHERE ((l.id = billing_due_configurations.lease_id) AND ((pr2.manager_id = auth.uid()) OR public.submanager_allows(pr2.manager_id, auth.uid(), 'can_create_invoices') OR (EXISTS ( SELECT 1
           FROM property_landlords pl2
          WHERE ((pl2.property_id = pr2.id) AND (pl2.landlord_user_id = auth.uid()))))))))) OR (EXISTS ( SELECT 1
   FROM user_roles
  WHERE ((user_roles.user_id = auth.uid()) AND (user_roles.role = 'webhost'::text)))))) WITH CHECK (((manager_user_id = auth.uid()) OR (landlord_user_id = auth.uid()) OR public.submanager_allows(billing_due_configurations.manager_user_id, auth.uid(), 'can_create_invoices') OR ((property_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM properties pr
  WHERE ((pr.id = billing_due_configurations.property_id) AND ((pr.manager_id = auth.uid()) OR public.submanager_allows(pr.manager_id, auth.uid(), 'can_create_invoices')))))) OR ((lease_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (leases l
     JOIN properties pr2 ON ((pr2.id = l.property_id)))
  WHERE ((l.id = billing_due_configurations.lease_id) AND ((pr2.manager_id = auth.uid()) OR public.submanager_allows(pr2.manager_id, auth.uid(), 'can_create_invoices')))))) OR (EXISTS ( SELECT 1
   FROM user_roles
  WHERE ((user_roles.user_id = auth.uid()) AND (user_roles.role = 'webhost'::text))))));

ALTER POLICY "manager_reads_credit" ON tenant_credit_ledger USING (((manager_id = auth.uid()) OR public.submanager_allows(tenant_credit_ledger.manager_id, auth.uid(), 'can_view_invoices')));

-- 058: three manager-facing RPCs failed at runtime on any call (schema drift):
-- get_collection_recovery_communications ORDER BY x.created_at on a subquery that did not select it;
-- get_manager_issued_payment_receipts used MAX(uuid) (no such aggregate); get_tenants_with_properties joined
-- a table 'property_units' that does not exist (units.unit_number is the label).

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
      SELECT c.created_at,c.id,c.recovery_case_id,c.channel,c.recipient,c.recipient_name,c.subject,c.message,c.scheduled_at,c.status,c.attempt_count,c.last_error,c.sent_at,i.invoice_number,greatest(0,coalesce(i.balance_due,0)) balance_due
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
    (array_agg(pa.property_id) FILTER (WHERE pa.property_id IS NOT NULL))[1],
    MAX(p.name) FILTER (WHERE p.name IS NOT NULL),
    (array_agg(pa.unit_id) FILTER (WHERE pa.unit_id IS NOT NULL))[1],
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
    pu.unit_number as unit_label,
    t.monthly_rent,
    t.move_in_date,
    t.created_at
  FROM tenants t
  LEFT JOIN properties p ON p.id = t.property_id
  LEFT JOIN units pu ON pu.id = t.unit_id
  WHERE t.manager_id = p_manager_id
  ORDER BY t.name;
END;
$function$;

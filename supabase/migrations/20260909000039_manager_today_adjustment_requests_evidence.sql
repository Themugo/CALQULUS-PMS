-- Manager governance: request-then-approve for waive/discount/write-off, a manager payment-evidence queue,
-- a Today strip (collected, overdue, held for owners, waiting, vacant) and a wider approvals queue.

-- 1. Adjustment requests: staff ask, the manager decides. Applying uses adjust_invoice_atomic unchanged.
CREATE TABLE IF NOT EXISTS public.invoice_adjustment_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id uuid NOT NULL REFERENCES public.invoices(id) ON DELETE CASCADE,
  tenant_id uuid, property_id uuid,
  manager_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  adjustment_type text NOT NULL CHECK (adjustment_type IN ('waive_penalty','discount','write_off')),
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  reason text NOT NULL CHECK (char_length(btrim(reason)) >= 5),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  decided_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  decided_at timestamptz, decision_note text, adjustment_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS invoice_adjustment_requests_one_pending ON public.invoice_adjustment_requests(invoice_id, adjustment_type) WHERE status='pending';
CREATE INDEX IF NOT EXISTS invoice_adjustment_requests_queue ON public.invoice_adjustment_requests(manager_id, status, created_at DESC);
ALTER TABLE public.invoice_adjustment_requests ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS invoice_adjustment_requests_read ON public.invoice_adjustment_requests;
CREATE POLICY invoice_adjustment_requests_read ON public.invoice_adjustment_requests FOR SELECT TO authenticated
  USING (manager_id = auth.uid() OR requested_by = auth.uid() OR public.is_webhost());
REVOKE INSERT, UPDATE, DELETE ON public.invoice_adjustment_requests FROM anon, authenticated;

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
  IF COALESCE(sp.restrict_to_assigned_properties,false) AND NOT (v.property_id = ANY(COALESCE(sp.assigned_property_ids,'{}'))) THEN RAISE EXCEPTION 'Invoice is outside your assigned properties' USING ERRCODE='42501'; END IF;
  IF v.status NOT IN ('pending','overdue','partially_paid') THEN RAISE EXCEPTION 'Only open invoices can be adjusted (status: %)', v.status USING ERRCODE='55000'; END IF;
  IF round(p_amount,2) > round(COALESCE(v.balance_due,0),2) THEN RAISE EXCEPTION 'Amount exceeds the outstanding balance (%)', round(COALESCE(v.balance_due,0),2) USING ERRCODE='22003'; END IF;
  INSERT INTO public.invoice_adjustment_requests(invoice_id,tenant_id,property_id,manager_id,adjustment_type,amount,reason,requested_by)
  VALUES (v.id,v.tenant_id,v.property_id,v.manager_id,p_type,round(p_amount,2),btrim(p_reason),auth.uid()) RETURNING * INTO r;
  RETURN jsonb_build_object('success',true,'request_id',r.id,'status','pending');
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'A request of this type is already waiting on this invoice' USING ERRCODE='23505';
END $$;

CREATE OR REPLACE FUNCTION public.decide_invoice_adjustment_request_atomic(p_request_id uuid, p_decision text, p_note text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE r public.invoice_adjustment_requests%ROWTYPE; res jsonb;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='28000'; END IF;
  IF p_decision NOT IN ('approved','rejected') THEN RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
  SELECT * INTO r FROM public.invoice_adjustment_requests WHERE id=p_request_id FOR UPDATE;
  IF r.id IS NULL THEN RAISE EXCEPTION 'Request not found' USING ERRCODE='P0002'; END IF;
  IF r.manager_id <> auth.uid() THEN RAISE EXCEPTION 'Only the account owner can decide adjustment requests' USING ERRCODE='42501'; END IF;
  IF r.status <> 'pending' THEN RETURN jsonb_build_object('success',true,'idempotent',true,'status',r.status); END IF;
  IF p_decision='rejected' AND char_length(btrim(COALESCE(p_note,''))) < 5 THEN RAISE EXCEPTION 'A reason of at least 5 characters is required to reject' USING ERRCODE='22023'; END IF;
  IF p_decision='approved' THEN
    res := public.adjust_invoice_atomic(r.invoice_id, r.adjustment_type, r.amount, r.reason);
  END IF;
  UPDATE public.invoice_adjustment_requests SET status=p_decision, decided_by=auth.uid(), decided_at=now(),
    decision_note=NULLIF(btrim(COALESCE(p_note,'')),''), adjustment_id=NULLIF(res->>'adjustment_id','')::uuid WHERE id=r.id;
  RETURN jsonb_build_object('success',true,'status',p_decision,'result',res);
END $$;

-- 2. Manager payment evidence: staff record money received outside the platform; the manager accepts it.
CREATE TABLE IF NOT EXISTS public.manager_payment_evidence (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manager_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  property_id uuid REFERENCES public.properties(id) ON DELETE SET NULL,
  tenant_id uuid REFERENCES public.tenants(id) ON DELETE SET NULL,
  invoice_id uuid NOT NULL REFERENCES public.invoices(id) ON DELETE CASCADE,
  reported_amount numeric(14,2) NOT NULL CHECK (reported_amount > 0),
  payment_date date NOT NULL,
  payment_method text NOT NULL,
  reference text, payer_name text, proof_url text, notes text,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','rejected')),
  review_notes text, transaction_id uuid,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT manager_payment_evidence_has_proof CHECK (NULLIF(btrim(COALESCE(reference,'')),'') IS NOT NULL OR NULLIF(btrim(COALESCE(proof_url,'')),'') IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS manager_payment_evidence_queue ON public.manager_payment_evidence(manager_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS manager_payment_evidence_ref_once ON public.manager_payment_evidence(manager_id, lower(btrim(reference))) WHERE reference IS NOT NULL AND status IN ('pending','accepted');
ALTER TABLE public.manager_payment_evidence ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS manager_payment_evidence_read ON public.manager_payment_evidence;
CREATE POLICY manager_payment_evidence_read ON public.manager_payment_evidence FOR SELECT TO authenticated
  USING (manager_id = auth.uid() OR created_by = auth.uid() OR public.is_webhost());
REVOKE INSERT, UPDATE, DELETE ON public.manager_payment_evidence FROM anon, authenticated;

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
    IF COALESCE(sp.restrict_to_assigned_properties,false) AND NOT (v.property_id = ANY(COALESCE(sp.assigned_property_ids,'{}'))) THEN RAISE EXCEPTION 'Invoice is outside your assigned properties' USING ERRCODE='42501'; END IF;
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

CREATE OR REPLACE FUNCTION public.review_manager_payment_evidence_atomic(p_evidence_id uuid, p_decision text, p_reason text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE e public.manager_payment_evidence%ROWTYPE; v public.invoices%ROWTYPE; v_tx uuid; v_alloc numeric:=0; v_excess numeric:=0;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='28000'; END IF;
  IF p_decision NOT IN ('accepted','rejected') THEN RAISE EXCEPTION 'Invalid evidence decision' USING ERRCODE='22023'; END IF;
  SELECT * INTO e FROM public.manager_payment_evidence WHERE id=p_evidence_id FOR UPDATE;
  IF e.id IS NULL THEN RAISE EXCEPTION 'Evidence not found' USING ERRCODE='P0002'; END IF;
  IF e.manager_id <> auth.uid() THEN RAISE EXCEPTION 'Only the account owner can review payment evidence' USING ERRCODE='42501'; END IF;
  IF e.status <> 'pending' THEN RETURN jsonb_build_object('ok',true,'idempotent',true,'status',e.status); END IF;
  IF p_decision='rejected' THEN
    IF char_length(btrim(COALESCE(p_reason,''))) < 5 THEN RAISE EXCEPTION 'A reason of at least 5 characters is required to reject' USING ERRCODE='22023'; END IF;
    UPDATE public.manager_payment_evidence SET status='rejected',review_notes=left(btrim(p_reason),500),reviewed_by=auth.uid(),reviewed_at=now(),updated_at=now() WHERE id=e.id;
    RETURN jsonb_build_object('ok',true,'status','rejected');
  END IF;
  SELECT * INTO v FROM public.invoices WHERE id=e.invoice_id FOR UPDATE;
  IF v.id IS NULL OR v.manager_id <> e.manager_id THEN RAISE EXCEPTION 'Invoice not found' USING ERRCODE='P0002'; END IF;
  IF v.status NOT IN ('pending','overdue','partially_paid') THEN RAISE EXCEPTION 'Invoice is no longer open (status: %)', v.status USING ERRCODE='55000'; END IF;
  INSERT INTO public.payment_transactions(tenant_id,manager_id,unit_id,property_id,invoice_id,amount,payment_type,payment_method,phone_number,bank_reference,status,initiated_at,completed_at,recorded_by,notes)
  VALUES (v.tenant_id,e.manager_id,v.unit_id,v.property_id,v.id,round(e.reported_amount,2),e.payment_method,e.payment_method,'',e.reference,'completed',now(),now(),auth.uid(),'Payment evidence accepted')
  RETURNING id INTO v_tx;
  SELECT public.process_invoice_payment(v.id,v_tx,e.reported_amount) INTO v_alloc;
  v_excess := round(GREATEST(e.reported_amount-COALESCE(v_alloc,0),0),2);
  IF v_excess > 0 AND v.tenant_id IS NOT NULL THEN
    INSERT INTO public.tenant_credit_ledger(tenant_id,manager_id,property_id,transaction_id,invoice_id,entry_type,amount,balance_after,description)
    SELECT v.tenant_id,e.manager_id,v.property_id,v_tx,v.id,'credit',v_excess,round(COALESCE((SELECT balance_after FROM public.tenant_credit_ledger WHERE tenant_id=v.tenant_id ORDER BY created_at DESC,id DESC LIMIT 1),0)+v_excess,2),'Advance payment credit from accepted evidence';
  END IF;
  UPDATE public.payment_transactions SET allocated_amount=round(COALESCE(v_alloc,0),2),is_partial=(COALESCE(v_alloc,0)<e.reported_amount),is_advance=(v_excess>0),credit_amount=v_excess,updated_at=now() WHERE id=v_tx;
  PERFORM public.issue_payment_receipt_atomic(v_tx);
  UPDATE public.manager_payment_evidence SET status='accepted',review_notes=NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),reviewed_by=auth.uid(),reviewed_at=now(),transaction_id=v_tx,updated_at=now() WHERE id=e.id;
  RETURN jsonb_build_object('ok',true,'status','accepted','transaction_id',v_tx,'allocated_amount',round(COALESCE(v_alloc,0),2),'credit_amount',v_excess);
END $$;

-- 3. One approvals queue, now also carrying adjustment requests and manager payment evidence.
CREATE OR REPLACE FUNCTION public._approvals_core(v_manager uuid, p_agency_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
BEGIN
  RETURN jsonb_build_object(
    'evidence',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',e.id,'amount',e.reported_amount,'payer',e.payer_name,'payment_date',e.payment_date,'status',e.status,'property_id',e.property_id) ORDER BY e.created_at)
      FROM (SELECT * FROM public.agency_payment_evidence WHERE agency_id=p_agency_id AND status IN ('pending','needs_review') ORDER BY created_at LIMIT 25) e),'[]'::jsonb),
    'manager_evidence',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',m.id,'amount',m.reported_amount,'payer',m.payer_name,'method',m.payment_method,'reference',m.reference,'payment_date',m.payment_date,'property_id',m.property_id,'invoice_id',m.invoice_id) ORDER BY m.created_at)
      FROM (SELECT * FROM public.manager_payment_evidence WHERE manager_id=v_manager AND status='pending' ORDER BY created_at LIMIT 25) m),'[]'::jsonb),
    'adjustments',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',r.id,'type',r.adjustment_type,'amount',r.amount,'reason',r.reason,'invoice_id',r.invoice_id,'property_id',r.property_id,'invoice_number',i.invoice_number) ORDER BY r.created_at)
      FROM (SELECT * FROM public.invoice_adjustment_requests WHERE manager_id=v_manager AND status='pending' ORDER BY created_at LIMIT 25) r LEFT JOIN public.invoices i ON i.id=r.invoice_id),'[]'::jsonb),
    'payouts',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',po.id,'amount',po.amount,'status',po.status,'property_id',po.property_id,'landlord_user_id',po.landlord_user_id,'period_start',po.period_start,'period_end',po.period_end) ORDER BY po.created_at)
      FROM (SELECT * FROM public.payout_requests WHERE manager_id=v_manager AND status IN ('pending','approved') ORDER BY created_at LIMIT 25) po),'[]'::jsonb),
    'notices',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',n.id,'tenant',n.tenant_name,'unit',n.unit_number,'property',n.property_name,'move_out',n.intended_move_out_date) ORDER BY n.created_at)
      FROM (SELECT * FROM public.vacation_notices WHERE manager_id=v_manager AND acknowledged_at IS NULL ORDER BY created_at LIMIT 25) n),'[]'::jsonb)
  );
END $$;

-- 4. Today strip for the Command center.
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
    'collected_today',COALESCE((SELECT round(SUM(p.amount),2) FROM public.payments p JOIN public.properties pr ON pr.id=p.property_id
        WHERE pr.manager_id=v AND p.status='completed' AND (COALESCE(p.completed_at,p.created_at) AT TIME ZONE 'Africa/Nairobi')::date=today),0),
    'collected_month',COALESCE((SELECT round(SUM(p.amount),2) FROM public.payments p JOIN public.properties pr ON pr.id=p.property_id
        WHERE pr.manager_id=v AND p.status='completed' AND date_trunc('month',COALESCE(p.completed_at,p.created_at) AT TIME ZONE 'Africa/Nairobi')=date_trunc('month',today::timestamp)),0),
    'overdue_amount',COALESCE((SELECT round(SUM(i.balance_due),2) FROM public.invoices i
        WHERE i.manager_id=v AND i.balance_due>0 AND i.due_date<today AND i.status NOT IN ('paid','cancelled','forgiven','refunded','failed')),0),
    'held_for_owners',round(held,2),
    'fee_earned',round(fee,2),
    'waiting_count',jsonb_array_length(q->'manager_evidence')+jsonb_array_length(q->'adjustments')+jsonb_array_length(q->'payouts')+jsonb_array_length(q->'notices'),
    'vacant_units',COALESCE((SELECT count(*) FROM public.units u JOIN public.properties pr ON pr.id=u.property_id WHERE pr.manager_id=v AND u.status='vacant'),0)
  );
END $$;

REVOKE ALL ON FUNCTION public.request_invoice_adjustment_atomic(uuid,text,numeric,text), public.decide_invoice_adjustment_request_atomic(uuid,text,text),
  public.submit_manager_payment_evidence_atomic(jsonb), public.review_manager_payment_evidence_atomic(uuid,text,text), public.get_manager_today_strip(), public._approvals_core(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.request_invoice_adjustment_atomic(uuid,text,numeric,text), public.decide_invoice_adjustment_request_atomic(uuid,text,text),
  public.submit_manager_payment_evidence_atomic(jsonb), public.review_manager_payment_evidence_atomic(uuid,text,text), public.get_manager_today_strip() TO authenticated,service_role;

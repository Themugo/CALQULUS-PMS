-- 066: transition_loan_application_atomic: a loan application with no property (or an unknown one) made v_manager NULL and
-- the ownership guard `v_manager <> auth.uid()` evaluated to NULL (not raised), letting any manager transition it.
CREATE OR REPLACE FUNCTION public.transition_loan_application_atomic(p_id uuid, p_status text)
 RETURNS loan_applications
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_row public.loan_applications%ROWTYPE; v_role text; v_manager uuid;
BEGIN
  SELECT role INTO v_role FROM public.user_roles WHERE user_id=auth.uid() AND role IN ('webhost','manager') ORDER BY CASE role WHEN 'webhost' THEN 1 ELSE 2 END LIMIT 1;
  IF v_role IS NULL THEN RAISE EXCEPTION 'Unauthorized loan application transition' USING ERRCODE='42501'; END IF;
  IF p_status NOT IN ('pending','under_review','approved','rejected','disbursed','repaid') THEN RAISE EXCEPTION 'Invalid loan status'; END IF;
  SELECT * INTO v_row FROM public.loan_applications WHERE id=p_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Loan application not found'; END IF;
  IF v_role='manager' THEN
    SELECT p.manager_id INTO v_manager FROM public.properties p WHERE p.id=v_row.property_id;
    IF v_manager IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION 'Loan application outside manager portfolio' USING ERRCODE='42501'; END IF;
  END IF;
  UPDATE public.loan_applications
  SET status=p_status,
      approved_date=CASE WHEN p_status='approved' THEN COALESCE(approved_date,now()) ELSE approved_date END,
      disbursed_date=CASE WHEN p_status='disbursed' THEN COALESCE(disbursed_date,now()) ELSE disbursed_date END,
      repayment_start_date=CASE WHEN p_status='disbursed' THEN COALESCE(repayment_start_date,CURRENT_DATE) ELSE repayment_start_date END,
      updated_at=now()
  WHERE id=p_id RETURNING * INTO v_row;
  RETURN v_row;
END;
$function$;

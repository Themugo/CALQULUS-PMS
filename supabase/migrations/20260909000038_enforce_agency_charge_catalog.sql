-- An agency that has defined a billing catalogue may only bill charges from it.
-- Core charges (rent, water, deposit, penalties) always pass; an agency with no catalogue is unaffected.
CREATE OR REPLACE FUNCTION public.enforce_agency_charge_catalog()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_manager uuid; v_agency uuid;
BEGIN
  IF lower(COALESCE(NEW.charge_type,'')) IN ('rent','water','deposit','penalty','late_fee','late_penalty','adjustment','credit') THEN
    RETURN NEW;
  END IF;
  SELECT manager_id INTO v_manager FROM public.invoices WHERE id=NEW.invoice_id;
  IF v_manager IS NULL THEN RETURN NEW; END IF;
  SELECT id INTO v_agency FROM public.agencies WHERE manager_id=v_manager LIMIT 1;
  IF v_agency IS NULL THEN RETURN NEW; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.agency_charge_catalog WHERE agency_id=v_agency AND is_active) THEN RETURN NEW; END IF;
  IF EXISTS (
    SELECT 1 FROM public.agency_charge_catalog c
    WHERE c.agency_id=v_agency AND c.is_active
      AND (lower(c.charge_type)=lower(NEW.charge_type) OR lower(c.code)=lower(NEW.charge_type))
  ) THEN RETURN NEW; END IF;
  RAISE EXCEPTION 'Charge "%" is not in the agency billing catalogue. Add it in Agency controls first.', NEW.charge_type USING ERRCODE='23514';
END $$;
DROP TRIGGER IF EXISTS trg_enforce_agency_charge_catalog ON public.invoice_line_items;
CREATE TRIGGER trg_enforce_agency_charge_catalog BEFORE INSERT ON public.invoice_line_items
  FOR EACH ROW EXECUTE FUNCTION public.enforce_agency_charge_catalog();

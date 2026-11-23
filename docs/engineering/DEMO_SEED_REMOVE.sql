-- Removes the demo data created by DEMO_SEED_MANAGER.sql (only rows under properties named 'DEMO %').
DO $$
DECLARE ids uuid[];
BEGIN
  SELECT array_agg(id) INTO ids FROM public.properties WHERE name LIKE 'DEMO %';
  IF ids IS NULL THEN RAISE NOTICE 'No demo properties found.'; RETURN; END IF;
  DELETE FROM public.payment_transactions WHERE property_id = ANY(ids);
  DELETE FROM public.invoices WHERE property_id = ANY(ids);
  DELETE FROM public.tenants WHERE property_id = ANY(ids);
  DELETE FROM public.property_landlords WHERE property_id = ANY(ids);
  DELETE FROM public.units WHERE property_id = ANY(ids);
  DELETE FROM public.properties WHERE id = ANY(ids);
  RAISE NOTICE 'Demo data removed.';
END $$;

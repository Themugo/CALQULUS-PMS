-- Demo data for a click-through of the manager portal. Safe to run once per manager; re-running adds nothing
-- (it stops if the demo properties already exist). Run in the Supabase SQL editor AFTER the migrations
-- and after you have signed up the manager (and optionally an owner) through the app.
--
-- 1. Put the two emails below. owner_email may be left as-is if you have no owner account yet.
-- 2. Run the whole script.
-- To remove the demo data later, run docs/engineering/DEMO_SEED_REMOVE.sql.

DO $$
DECLARE
  manager_email text := 'manager@example.com';   -- <<< CHANGE: the manager you signed up with
  owner_email   text := 'owner@example.com';     -- <<< CHANGE (optional): an owner/landlord account
  m uuid; o uuid; p1 uuid; p2 uuid; u record; t uuid; n int := 0; inv uuid;
  names text[] := ARRAY['Amina Wanjiru','Brian Otieno','Cynthia Mwangi','David Kiprop'];
BEGIN
  SELECT id INTO m FROM auth.users WHERE lower(email)=lower(manager_email);
  IF m IS NULL THEN RAISE EXCEPTION 'No user with email %: sign up first or fix manager_email', manager_email; END IF;
  IF EXISTS (SELECT 1 FROM public.properties WHERE manager_id=m AND name LIKE 'DEMO %') THEN
    RAISE NOTICE 'Demo data already exists for this manager; nothing added.'; RETURN;
  END IF;
  SELECT id INTO o FROM auth.users WHERE lower(email)=lower(owner_email) AND id<>m;

  INSERT INTO public.properties(name,address,manager_id) VALUES ('DEMO Riverside Apartments','Ngong Road, Nairobi',m) RETURNING id INTO p1;
  INSERT INTO public.properties(name,address,manager_id) VALUES ('DEMO Lakeview Court','Milimani, Kisumu',m) RETURNING id INTO p2;

  FOR u IN SELECT * FROM (VALUES (p1,'R1','occupied'),(p1,'R2','occupied'),(p1,'R3','vacant'),(p2,'L1','occupied'),(p2,'L2','occupied'),(p2,'L3','vacant')) v(pid,num,st) LOOP
    INSERT INTO public.units(property_id,unit_number,status) VALUES (u.pid,u.num,u.st);
  END LOOP;

  FOR u IN SELECT un.id uid, un.property_id pid, un.unit_number FROM public.units un WHERE un.property_id IN (p1,p2) AND un.status='occupied' ORDER BY (un.property_id <> p1), un.unit_number LOOP
    n := n + 1;
    INSERT INTO public.tenants(name,email,status,unit,unit_id,property_id,manager_id)
      VALUES (names[n], 'demo.tenant'||n||'@example.com','active',u.unit_number,u.uid,u.pid,m) RETURNING id INTO t;
    -- n=1 paid this month, n=2 overdue ~10 days, n=3 overdue ~45 days, n=4 overdue ~100 days
    INSERT INTO public.invoices(amount,balance_due,due_date,invoice_number,status,tenant_id,property_id,unit_id,manager_id,invoice_type)
      VALUES (20000, CASE WHEN n=1 THEN 0 ELSE 20000 END,
              CASE n WHEN 1 THEN current_date-3 WHEN 2 THEN current_date-10 WHEN 3 THEN current_date-45 ELSE current_date-100 END,
              'DEMO-'||n, CASE WHEN n=1 THEN 'paid' ELSE 'overdue' END, t,u.pid,u.uid,m,'rent') RETURNING id INTO inv;
    IF n=1 THEN
      INSERT INTO public.payment_transactions(tenant_id,manager_id,unit_id,property_id,invoice_id,amount,payment_type,payment_method,phone_number,status,initiated_at,completed_at,recorded_by)
        VALUES (t,m,u.uid,u.pid,inv,20000,'rent','bank','','completed',now(),now(),m);
    END IF;
  END LOOP;

  IF o IS NOT NULL THEN
    INSERT INTO public.property_landlords(property_id,landlord_user_id,manager_id,revenue_share_pct,operating_model,management_fee_pct)
      VALUES (p1,o,m,100,'agency_collects_full_management',10);
    -- payment_destination is derived from operating_model, so the owner-collects case is set through the model.
    INSERT INTO public.property_landlords(property_id,landlord_user_id,manager_id,revenue_share_pct,operating_model,management_fee_pct)
      VALUES (p2,o,m,100,'manager_operates_landlord_collects',8);
  END IF;
  RAISE NOTICE 'Demo data created: 2 properties, 6 units, 4 tenants, 4 invoices%', CASE WHEN o IS NULL THEN ' (no owner linked)' ELSE ' and owner links' END;
END $$;

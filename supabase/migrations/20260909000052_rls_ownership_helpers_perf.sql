-- 052: RLS performance. Policies that joined tenants/units/properties/invoices inline made
-- Postgres expand those tables' own policies recursively (payment_transactions: ~1,600 plan
-- nodes, ~10 s executor start-up on a tiny table; invoices ~3.5 s). The checks below are
-- identical in meaning but run through SECURITY DEFINER lookups that do not re-enter RLS.
CREATE OR REPLACE FUNCTION public.manager_owns_unit(p_unit_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $f$
  SELECT EXISTS (SELECT 1 FROM public.units u JOIN public.properties p ON p.id = u.property_id
                 WHERE u.id = p_unit_id AND p.manager_id = auth.uid());
$f$;
CREATE OR REPLACE FUNCTION public.manager_owns_tenant(p_tenant_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $f$
  SELECT EXISTS (SELECT 1 FROM public.tenants t JOIN public.units u ON u.id = t.unit_id
                 JOIN public.properties p ON p.id = u.property_id
                 WHERE t.id = p_tenant_id AND p.manager_id = auth.uid());
$f$;
CREATE OR REPLACE FUNCTION public.manager_owns_invoice(p_invoice_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $f$
  SELECT EXISTS (SELECT 1 FROM public.invoices i JOIN public.tenants t ON t.id = i.tenant_id
                 JOIN public.units u ON u.id = t.unit_id JOIN public.properties p ON p.id = u.property_id
                 WHERE i.id = p_invoice_id AND p.manager_id = auth.uid());
$f$;
REVOKE ALL ON FUNCTION public.manager_owns_unit(uuid), public.manager_owns_tenant(uuid), public.manager_owns_invoice(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.manager_owns_unit(uuid), public.manager_owns_tenant(uuid), public.manager_owns_invoice(uuid) TO authenticated;

ALTER POLICY tenants_select ON public.tenants USING (
  (auth.role() = 'authenticated'::text) AND (
    ((auth.jwt() ->> 'role'::text) = 'service_role'::text)
    OR ((role_in('manager'::text) OR role_in('agency'::text)) AND public.manager_owns_unit(tenants.unit_id))
    OR (id IN (SELECT caller_tenant_ids() AS caller_tenant_ids))));

ALTER POLICY invoices_select ON public.invoices USING (
  (auth.role() = 'authenticated'::text) AND (
    ((auth.jwt() ->> 'role'::text) = 'service_role'::text)
    OR (EXISTS (SELECT 1 FROM user_roles WHERE user_roles.user_id = auth.uid() AND user_roles.role = ANY (ARRAY['manager'::text, 'agency'::text]))
        AND public.manager_owns_tenant(invoices.tenant_id))
    OR (tenant_id IN (SELECT caller_tenant_ids() AS caller_tenant_ids))));

ALTER POLICY payment_transactions_select ON public.payment_transactions USING (
  (auth.role() = 'authenticated'::text) AND (
    ((auth.jwt() ->> 'role'::text) = 'service_role'::text)
    OR (EXISTS (SELECT 1 FROM user_roles ur WHERE ur.user_id = auth.uid() AND ur.role = ANY (ARRAY['manager'::text, 'agency'::text]))
        AND public.manager_owns_invoice(payment_transactions.invoice_id))));

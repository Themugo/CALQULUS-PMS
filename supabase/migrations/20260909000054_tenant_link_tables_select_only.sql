-- 054: tenants could INSERT/UPDATE/DELETE rows in tenant_unit_links and tenant_guarantors (and
-- unit_utility_meters policy) through the generic FOR ALL access policy: e.g. a tenant could insert a link
-- tying themselves to another manager's property/unit with that manager's id. The generic policy is now
-- SELECT-only; writes stay with the manager_* FOR ALL policies (manager_id = auth.uid()). No frontend code writes these tables.

DROP POLICY IF EXISTS "Tenant unit links access policy" ON public.tenant_unit_links;
CREATE POLICY "Tenant unit links access policy" ON public.tenant_unit_links FOR SELECT TO authenticated USING (((manager_id = auth.uid()) OR (property_id IN ( SELECT properties.id FROM properties WHERE (properties.manager_id = auth.uid()))) OR (tenant_id IN ( SELECT caller_tenant_ids() AS caller_tenant_ids))));

DROP POLICY IF EXISTS "Tenant guarantors access policy" ON public.tenant_guarantors;
CREATE POLICY "Tenant guarantors access policy" ON public.tenant_guarantors FOR SELECT TO authenticated USING (((manager_id = auth.uid()) OR (tenant_id IN ( SELECT tenants.id FROM tenants WHERE (tenants.manager_id = auth.uid()))) OR (tenant_id IN ( SELECT caller_tenant_ids() AS caller_tenant_ids))));

DROP POLICY IF EXISTS "Unit utility meters access policy" ON public.unit_utility_meters;
CREATE POLICY "Unit utility meters access policy" ON public.unit_utility_meters FOR SELECT TO authenticated USING (((manager_id = auth.uid()) OR (property_id IN ( SELECT properties.id FROM properties WHERE (properties.manager_id = auth.uid()))) OR (tenant_id IN ( SELECT caller_tenant_ids() AS caller_tenant_ids))));

-- 050: pin search_path on SECURITY DEFINER functions that lacked it (hijack hardening). No body changes.
ALTER FUNCTION auto_generate_platform_invoices() SET search_path = public;
ALTER FUNCTION check_tier_allows_property(uuid,text) SET search_path = public;
ALTER FUNCTION escalate_overdue_manager_invoices() SET search_path = public;
ALTER FUNCTION generate_invoice_number(uuid) SET search_path = public;
ALTER FUNCTION get_trusted_devices(uuid) SET search_path = public;
ALTER FUNCTION is_landlord_managed(uuid) SET search_path = public;
ALTER FUNCTION is_mfa_required(uuid) SET search_path = public;
ALTER FUNCTION log_webhost_tenant_access_attempt() SET search_path = public;
ALTER FUNCTION on_manager_approved() SET search_path = public;
ALTER FUNCTION role_in(text) SET search_path = public;
ALTER FUNCTION set_invoice_number() SET search_path = public;
ALTER FUNCTION sync_property_occupied_count() SET search_path = public;
ALTER FUNCTION sync_unit_on_tenant_change() SET search_path = public;
ALTER FUNCTION update_provider_rating() SET search_path = public;

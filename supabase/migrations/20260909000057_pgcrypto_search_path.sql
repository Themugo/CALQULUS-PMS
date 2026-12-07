-- 057: functions pinned to search_path = public call pgcrypto functions (digest/hmac/crypt/gen_salt/gen_random_bytes)
-- unqualified. On Supabase pgcrypto lives in the "extensions" schema, so those calls fail with
-- "function digest(text, unknown) does not exist" (device sessions, shared payment links, activation tokens).
-- Adding "extensions" to the path is harmless if pgcrypto is in public. No function bodies change.
ALTER FUNCTION check_shared_payment_attempt_atomic(text) SET search_path = public, extensions;
ALTER FUNCTION claim_portal_device_session_atomic(text,text,text) SET search_path = public, extensions;
ALTER FUNCTION close_agency_financial_period_atomic(uuid,date,date,text) SET search_path = public, extensions;
ALTER FUNCTION consume_shared_payment_link_atomic(text,text) SET search_path = public, extensions;
ALTER FUNCTION create_portal_device_authorization_atomic(text) SET search_path = public, extensions;
ALTER FUNCTION create_tenant_payment_share_link_atomic(uuid[],integer,text,text) SET search_path = public, extensions;
ALTER FUNCTION get_public_payment_share(text,text) SET search_path = public, extensions;
ALTER FUNCTION get_public_payment_share_status(text,uuid,text) SET search_path = public, extensions;
ALTER FUNCTION heartbeat_portal_device_session_atomic(text) SET search_path = public, extensions;
ALTER FUNCTION lock_signed_contract_atomic(uuid) SET search_path = public, extensions;
ALTER FUNCTION verify_public_payment_share(text,text) SET search_path = public, extensions;

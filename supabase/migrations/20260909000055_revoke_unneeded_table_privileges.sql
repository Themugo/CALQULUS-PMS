-- 055: defense in depth. The API roles hold TRUNCATE / REFERENCES / TRIGGER on every public table
-- (Supabase default grants). TRUNCATE ignores RLS, and none of the three is used through the REST API.
-- audit_logs is append-only for users: UPDATE/DELETE were granted but only blocked by the absence of
-- policies. Not touching SELECT/INSERT/UPDATE/DELETE elsewhere: RLS policies govern those.
REVOKE TRUNCATE, REFERENCES, TRIGGER ON ALL TABLES IN SCHEMA public FROM anon, authenticated;
REVOKE UPDATE, DELETE ON public.audit_logs FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLES FROM anon, authenticated;

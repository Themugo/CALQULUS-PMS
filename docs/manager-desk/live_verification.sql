-- READ-ONLY checks. Safe to run on the live project after migrations 037 to 047 are applied.
select 'migrations 037-047 present' as check,
  case when (select count(*) from supabase_migrations.schema_migrations where version between '20260909000037' and '20260909000047') = 11 then 'PASS' else 'FAIL' end as result;
select 'RLS on every public table', case when count(*) = 0 then 'PASS' else 'FAIL: '||string_agg(relname, ',') end
  from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity;
select 'can_manage_property_scope no longer trusts bare membership', case when pg_get_functiondef('public.can_manage_property_scope(uuid)'::regprocedure) like '%finance_scope_manager_id%' then 'PASS' else 'FAIL' end;
select 'maintenance sub policy checks manager', case when (select qual from pg_policies where tablename='maintenance_requests' and policyname='submanager_reads_assigned_maintenance') like '%spa.manager_id%' then 'PASS' else 'FAIL' end;
select 'treasury_control_settings write is manager-only', case when (select count(*) from pg_policies where tablename='treasury_control_settings' and cmd='ALL' and qual like '%is_manager_self%') = 1 then 'PASS' else 'FAIL' end;
select 'dashboard RPC no longer reads deposit_refunds.manager_id', case when pg_get_functiondef('public.get_manager_dashboard_stats(uuid)'::regprocedure) not like '%FROM deposit_refunds WHERE manager_id%' then 'PASS' else 'FAIL' end;
select 'dashboard RPC revenue uses payment_transactions', case when pg_get_functiondef('public.get_manager_dashboard_stats(uuid)'::regprocedure) like '%allocated_amount%' then 'PASS' else 'FAIL' end;
select 'maintenance rows with no property_id (informational)', count(*)::text from public.maintenance_requests where property_id is null;
select 'completed payments with unallocated remainder (informational)', count(*)::text from public.payment_transactions where status='completed' and coalesce(amount,0) - coalesce(allocated_amount,0) - coalesce(credit_amount,0) > 0.005;
select 'opt-out tables present', case when to_regclass('public.communication_opt_outs') is not null and to_regclass('public.notification_dedup') is not null then 'PASS' else 'FAIL' end;

-- 060: SECURITY: _approvals_core, _arrears_ageing_core and _client_money_core are internal helpers that take a
-- manager id and perform NO caller check. They were executable by every authenticated user, so any logged-in
-- account (tenant, payer, stranger) could read another manager's approvals queue, arrears ageing with top
-- debtor names, and client-money/landlord payout figures by passing that manager's uuid.
-- The public wrappers (get_manager_*) do the finance-scope check and are SECURITY DEFINER, so they keep working.
REVOKE EXECUTE ON FUNCTION public._approvals_core(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._arrears_ageing_core(uuid, boolean) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._client_money_core(uuid, uuid, date, date, uuid) FROM PUBLIC, anon, authenticated;

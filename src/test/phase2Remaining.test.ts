import fs from "node:fs";
import { describe, expect, it } from "vitest";

const read = (p: string) => fs.readFileSync(p, "utf8");

describe("Migration 042: cash-based dashboard revenue", () => {
  const sql = read("supabase/migrations/20260909000042_dashboard_rpc_cash_revenue.sql");
  it("sums completed payment_transactions, not paid invoices", () => {
    expect(sql).toMatch(/'revenue_mtd'[\s\S]*payment_transactions pt[\s\S]*pt\.status = 'completed'/);
    expect(sql).not.toMatch(/'revenue_mtd', COALESCE\(\(\s*SELECT SUM\(amount\)\s*FROM invoices/);
    expect(sql).toContain("Africa/Nairobi");
  });
  it("keeps the deposit_refunds fix", () => {
    expect(sql).toContain("dr.tenant_id IN");
  });
});

describe("Migration 043: maintenance property link", () => {
  const sql = read("supabase/migrations/20260909000043_maintenance_property_link.sql");
  it("is additive and only fills an unambiguous match", () => {
    expect(sql).not.toMatch(/DROP (TABLE|COLUMN)/i);
    expect(sql).toContain("IF v_n = 1");
    expect(sql).toContain("p.manager_id=NEW.manager_id");
  });
});

describe("SMS opt-out toggle and duplicate guard", () => {
  const fn = read("supabase/functions/set-tenant-sms-opt-out/index.ts");
  const bulk = read("supabase/functions/send-bulk-sms/index.ts");
  it("reuses the existing opt-out system and never trusts a client phone number", () => {
    expect(fn).toContain("record_comms_opt_out");
    expect(fn).toContain("clear_comms_opt_out");
    expect(fn).toContain("is_comms_opted_out");
    expect(fn).not.toMatch(/phoneNumber|phone\s*[:}]\s*body/);
    expect(fn).toContain("managerIds.includes(tenant.manager_id)");
  });
  it("is JWT-verified in config", () => {
    expect(read("supabase/config.toml")).toMatch(/\[functions\.set-tenant-sms-opt-out\]\s*verify_jwt = true/);
  });
  it("does not add a parallel opt-out column", () => {
    expect(fs.existsSync("supabase/migrations/20260909000044_tenant_sms_opt_out.sql")).toBe(false);
    expect(bulk).not.toContain("sms_opt_out");
  });
  it("send-bulk-sms still de-duplicates and scopes to own tenants, and sendSms gates opt-outs", () => {
    expect(bulk).toContain("seenNumbers");
    expect(bulk).toContain("ownedPhones.has");
    expect(read("supabase/functions/_shared/sms.ts")).toContain("checkSendAllowed");
  });
  it("tenant profile renders the toggle", () => {
    expect(read("src/features/tenants/components/TenantProfilePanel.tsx")).toContain("<TenantSmsPreference");
  });
});

describe("Approvals queue hook tolerates partial payloads", () => {
  it("normalises missing arrays", () => {
    const src = read("src/features/agency/lib/useAgencyMoney.ts");
    expect(src).toContain("manager_evidence: q.manager_evidence ?? []");
    expect(src).toContain("notices: q.notices ?? []");
  });
});

describe("Migration 044: rent collected is the applied amount", () => {
  const sql = read("supabase/migrations/20260909000044_dashboard_rpc_rent_collected_allocated.sql");
  it("uses allocated_amount (or amount minus credit) in RPC and Today strip", () => {
    expect(sql.match(/COALESCE\(pt\.allocated_amount, pt\.amount - COALESCE\(pt\.credit_amount,0\)\)/g)?.length).toBe(2);
    expect(sql).toContain("COALESCE(p.allocated_amount, p.amount - COALESCE(p.credit_amount,0))");
  });
  it("client cash helper selects allocation columns", () => {
    const src = read("src/features/dashboard/lib/dashboardStats.ts");
    expect(src).toContain("select('amount, allocated_amount, credit_amount')");
  });
});

describe("send-bulk-sms cross-request duplicate guard", () => {
  const bulk = read("supabase/functions/send-bulk-sms/index.ts");
  it("claims a dedup key per manager, number and message per hour before sending", () => {
    expect(bulk).toContain("sendOnce(");
    expect(bulk).toContain('type: "bulk-sms"');
    expect(bulk).toContain("utcHour");
    expect(bulk).toContain("SHA-256");
  });
  it("fails closed when the dedup service cannot be reached", () => {
    expect(bulk).toContain("so it was not sent");
  });
});

describe("overdue maintenance digest re-run safety", () => {
  it("claims one dedup key per manager per day", () => {
    const src = read("supabase/functions/send-overdue-maintenance-notifications/index.ts");
    expect(src).toContain('type: "overdue-maint-digest"');
    expect(src).toContain("window: todayStr");
  });
});

describe("Property scope selector", () => {
  it("discards a stored property id that is not in the RLS-visible option list", async () => {
    const { resolveSelectedProperty } = await import("@/features/properties/lib/PropertyScope");
    const opts = [{ id: "a", name: "A" }, { id: "b", name: "B" }];
    expect(resolveSelectedProperty("b", opts)).toBe("b");
    expect(resolveSelectedProperty("zzz", opts)).toBeNull();
    expect(resolveSelectedProperty(null, opts)).toBeNull();
    expect(resolveSelectedProperty("a", [])).toBeNull();
  });
  it("options come from the RLS-filtered properties table and the dashboard states its limits", () => {
    expect(read("src/features/properties/lib/PropertyScope.tsx")).toContain('.from("properties").select("id, name")');
    const dash = read("src/features/dashboard/pages/Dashboard.tsx");
    expect(dash).toContain("scopedPropertyId");
    expect(dash).toContain("still cover your whole portfolio");
  });
  it("selector is mounted in the header and provider wraps the routes", () => {
    expect(read("src/shared/components/layout/Header.tsx")).toContain("<PropertyScopeSelect />");
    expect(read("src/App.tsx")).toContain("<PropertyScopeProvider>");
  });
});

describe("Migration 045: sub-manager maintenance policy is manager-scoped", () => {
  const sql = read("supabase/migrations/20260909000045_maintenance_submanager_policy_manager_scope.sql");
  it("requires the same manager on assignment, property and request", () => {
    expect(sql).toContain("spa.manager_id = maintenance_requests.manager_id");
    expect(sql).toContain("p.manager_id = maintenance_requests.manager_id");
  });
  it("prefers property_id and only name-matches rows without one", () => {
    expect(sql).toContain("maintenance_requests.property_id = spa.property_id");
    expect(sql).toContain("maintenance_requests.property_id IS NULL AND p.name = maintenance_requests.property_name");
  });
});

describe("Migration 046: sub-manager scope helper hardening", () => {
  const sql = read("supabase/migrations/20260909000046_submanager_scope_helper_hardening.sql");
  it("no longer grants every manager_submanagers row", () => {
    const fn = sql.slice(sql.indexOf("FUNCTION public.can_manage_property_scope"), sql.indexOf("FUNCTION public.can_read_operations_scope"));
    expect(fn).toContain("finance_scope_manager_id()");
    expect(fn).toContain("is_manager_self");
  });
  it("finance FOR ALL policies are manager-only and subs get read-only policies", () => {
    for (const t of ["treasury_control_settings", "expense_commitments", "management_budgets", "management_budget_lines"]) {
      expect(sql).toMatch(new RegExp(`ON public\\.${t} FOR ALL[^;]*is_manager_self`));
      expect(sql).toMatch(new RegExp(`ON public\\.${t} FOR SELECT[^;]*can_manage_property_scope`));
    }
  });
  it("vendor tables separate read and write scopes", () => {
    expect(sql).toContain("can_write_operations_scope(manager_id)");
    expect(sql).toMatch(/management_vendors_manager_scope_insert/);
  });
});

describe("Migration 047: payment collection scope", () => {
  it("sub-managers qualify only through finance scope", () => {
    const sql = read("supabase/migrations/20260909000047_payment_scope_submanager_hardening.sql");
    expect(sql).not.toContain("manager_submanagers");
    expect((sql.match(/finance_scope_manager_id\(\) IS NOT DISTINCT FROM v_property\.manager_id/g) ?? []).length).toBe(2);
  });
});

describe("Migration 048: permission-aware sub-manager checks", () => {
  const sql = read("supabase/migrations/20260909000048_submanager_permission_helper.sql");
  it("defines a helper that needs a permission flag and an unrestricted sub-manager", () => {
    expect(sql).toContain("FUNCTION public.submanager_allows");
    expect(sql).toMatch(/restrict_to_assigned_properties, false\) = false/);
    expect(sql).toContain("ELSE false END");
  });
  it("rewrites many RPCs and no membership-only EXISTS remains in rewritten bodies", () => {
    expect((sql.match(/public\.submanager_allows\(/g) ?? []).length).toBeGreaterThan(80);
    expect(sql).not.toMatch(/EXISTS\s*\(\s*SELECT\s+1\s+FROM\s+(public\.)?manager_submanagers\s+ms\s+WHERE\s+ms\.manager_id\s*=\s*\w+\s+AND\s+ms\.submanager_user_id\s*=\s*(v_uid|auth\.uid\(\))\s*\)/);
  });
  it("fixes the always-true renewal-case policy", () => {
    expect(sql).toContain("submanager_allows(lease_renewal_cases.manager_id, auth.uid(), 'can_view_leases')");
  });
  it("keeps payout RPCs manager-only", () => {
    expect(sql).toMatch(/MANAGER_ONLY/);
  });
});

describe("Unallocated cash visibility", () => {
  it("is computed from completed transactions and shown on the collections tab", () => {
    const lib = read("src/features/dashboard/lib/dashboardStats.ts");
    expect(lib).toContain("fetchUnallocatedCash");
    expect(lib).toMatch(/gap > 0\.005/);
    expect(read("src/features/dashboard/pages/Dashboard.tsx")).toContain('data-testid="unallocated-cash"');
  });
});

describe("Cold deep link", () => {
  it("does not re-pick the unassigned tenant fallback before roles load", () => {
    const s = read("src/features/auth/AuthContext.tsx");
    expect(s).toContain("!devAccessEnabled && userRolesList.length === 0 && !currentRoleName");
  });
});

describe("Migration 049: broadcast needs notice permission", () => {
  it("requires can_send_notices for sub-managers", () => {
    expect(read("supabase/migrations/20260909000049_broadcast_requires_notice_permission.sql")).toContain("COALESCE(sp.can_send_notices,false)");
  });
});

describe("Migration 050: pinned search_path", () => {
  it("only alters search_path, never function bodies", () => {
    const sql = read("supabase/migrations/20260909000050_pin_definer_search_path.sql");
    const lines = sql.split("\n").filter((l) => l && !l.startsWith("--"));
    expect(lines.length).toBeGreaterThan(5);
    for (const l of lines) expect(l).toMatch(/^ALTER FUNCTION .* SET search_path = public;$/);
  });
});

describe("Landlord audit: edge function hardening", () => {
  it("process-payment enforces can_record_payments and derives property/actor on the JWT path", () => {
    const s = read("supabase/functions/process-payment/index.ts");
    expect(s).toContain("can_record_payments");
    expect(s).toContain("propertyId: isServiceCall ? propertyId : trustedPropertyId");
    expect(s).toContain("recordedBy: isServiceCall ? recordedBy : (callerUserId ?? undefined)");
  });
  it("statements are limited to the calling manager's own properties and hide tenants from landlords", () => {
    const s = read("supabase/functions/generate-landlord-statement/index.ts");
    expect(s).toContain("linksQuery.eq(\"manager_id\"");
    expect(s).toContain("legacyQuery.eq(\"manager_id\"");
    expect(s).toContain("const { tenants: _omit, ...inv } = p.invoices");
  });
  it("bank-detail notices are manager-only (no webhost, no sub-manager)", () => {
    const s = read("supabase/functions/send-bank-details-notification/index.ts");
    expect(s).toContain('role !== "manager"');
    expect(s).not.toMatch(/"webhost"\]\.includes/);
  });
  it("payout functions call the RPCs with the caller's JWT, not the service role", () => {
    for (const f of ["create-payout", "execute-payout"]) {
      const s = read(`supabase/functions/${f}/index.ts`);
      expect(s).toContain("callerRpcClient(req).rpc(");
      expect(s).not.toMatch(/\bsupabase\.rpc\("(create_payout_request_atomic|transition_payout_request_atomic)"/);
    }
  });
});

describe("Shared payment in-flight guard", () => {
  it("rejects a second prompt while one is pending for the same bills", () => {
    const s = read("supabase/functions/initiate-shared-payment/index.ts");
    expect(s).toContain("already in progress");
    expect(s).toMatch(/\.in\('status', \['initiating', 'pending'\]\)/);
  });
});

describe("Tenant audit: rate limiter works with check_rate_limit grants", () => {
  it("runs through a service-role client and maps non-uuid keys to a uuid", () => {
    const s = read("supabase/functions/_shared/rateLimit.ts");
    expect(s).toContain("rateLimitClient(supabase).rpc(\"check_rate_limit\"");
    expect(s).toContain("rateLimitSubject(userId)");
    expect(s).toContain("SUPABASE_SERVICE_ROLE_KEY");
  });
});

describe("Migration 051: payer unit link", () => {
  it("no longer lets a payer link their own party to any unit", () => {
    const sql = read("supabase/migrations/20260909000051_payer_unit_link_manager_only.sql");
    expect(sql).toContain("Unit payer link unauthorized");
    expect(sql).not.toContain("pp.user_id=auth.uid()");
  });
});

describe("Tenant audit: dispute, notifications, status checks", () => {
  it("create-dispute calls the RPC with the caller JWT and validates evidence links", () => {
    const s = read("supabase/functions/create-dispute/index.ts");
    expect(s).toContain("ctx.supabaseUser.rpc(\"create_dispute_atomic\"");
    expect(s).toContain("badEvidence");
  });
  it("notify-manager-payment is service-pipeline only", () => {
    const s = read("supabase/functions/notify-manager-payment/index.ts");
    expect(s).toContain("only the service pipeline may announce payments");
    expect(s).not.toContain('.from("manager_submanagers")');
  });
  it("receipt-upload notice is sanitised and rate limited", () => {
    const s = read("supabase/functions/notify-manager-receipt-upload/index.ts");
    expect(s).toContain('checkRateLimit(supabaseAdmin, user.id, "notify-manager-receipt-upload"');
  });
  it("stk status check requires a non-null tenant match", () => {
    expect(read("supabase/functions/verify-mpesa-stk-status/index.ts")).toContain("!!roleRow?.tenant_id");
  });
});

describe("Migration 052: RLS ownership helpers (performance)", () => {
  it("uses definer lookups instead of inline joins in the heavy select policies", () => {
    const sql = read("supabase/migrations/20260909000052_rls_ownership_helpers_perf.sql");
    for (const fn of ["manager_owns_unit", "manager_owns_tenant", "manager_owns_invoice"]) {
      expect(sql).toContain(`FUNCTION public.${fn}`);
    }
    expect(sql).toMatch(/SECURITY DEFINER SET search_path = public/);
    expect(sql).toContain("ALTER POLICY payment_transactions_select");
    expect(sql).toContain("service_role");
  });
});

describe("Migrations 053/054: tenant write surface", () => {
  it("053 limits direct tenant self-updates to profile columns", () => {
    const sql = read("supabase/migrations/20260909000053_tenant_self_update_guard.sql");
    expect(sql).toContain("current_user <> 'authenticated'");
    expect(sql).toContain("Tenants may only update their own profile details");
    for (const c of ["manager_id", "monthly_rent", "deposit_balance", "status", "credit_score", "portal_access_until"]) {
      expect(sql.split("v_allowed text[]")[1].split("];")[0]).not.toContain(`'${c}'`);
    }
  });
  it("054 makes the generic tenant link policies SELECT-only", () => {
    const sql = read("supabase/migrations/20260909000054_tenant_link_tables_select_only.sql");
    expect((sql.match(/FOR SELECT TO authenticated/g) ?? []).length).toBe(3);
    expect(sql.split("\n").filter((l) => !l.startsWith("--")).join("\n")).not.toMatch(/FOR ALL/);
  });
});

describe("Tenant audit follow-ups: low-severity edge function items", () => {
  const fn = (n: string) => read(`supabase/functions/${n}/index.ts`);
  it("service-key comparisons are timing-safe", () => {
    for (const n of ["send-push-notification", "apply-credit", "seed-maintenance"]) {
      expect(fn(n)).toContain("isServiceRoleRequest(req)");
      expect(fn(n)).not.toMatch(/=== `Bearer \$\{|!== `Bearer \$\{/);
    }
    expect(fn("process-payment")).toContain("isServiceRoleRequest(req)");
  });
  it("paystack has an in-flight guard and strict phone normalisation", () => {
    const s = fn("initiate-paystack-payment");
    expect(s).toContain("normalizeKenyanMsisdn(phoneNumber)");
    expect(s).toContain("already in progress");
  });
  it("verify-mpesa-payment scopes the lookup to the caller", () => {
    expect(fn("verify-mpesa-payment")).toContain('query = query.eq("tenant_id", callerTenantId');
  });
  it("create-tenant-account throttles the unauthenticated invitee path by IP", () => {
    expect(fn("create-tenant-account")).toContain("create-tenant-account-invitee");
  });
  it("invoice checkout is scoped, status-limited and uses a fixed return origin", () => {
    const s = fn("create-invoice-checkout");
    expect(s).toContain("Forbidden: you cannot pay this invoice");
    expect(s).toContain('["pending", "partially_paid", "overdue", "failed"]');
    expect(s).toContain('getEnv("SITE_URL"');
  });
  it("signature notice needs a recently signed contract; maintenance notice limits tenants to 'created'", () => {
    expect(fn("send-signature-notification")).toContain("no recently signed contract");
    expect(fn("send-maintenance-notification")).toContain('type !== "created"');
  });
  it("bank-detail notice takes the sender name from the database", () => {
    expect(fn("send-bank-details-notification")).toContain('.from("profiles").select("full_name").eq("id", effectiveManagerId)');
  });
});

describe("migrations 055-058", () => {
  const m = (n: string) => read(`supabase/migrations/${n}`);
  it("055 revokes table privileges and 056 fixes the agency column", () => {
    expect(m("20260909000055_revoke_unneeded_table_privileges.sql")).toMatch(/REVOKE/i);
    expect(m("20260909000056_fix_tenant_agency_policy_property_agency_column.sql")).not.toMatch(/property_agency_id/);
  });
  it("057 puts extensions on the pgcrypto function search_path", () => {
    expect(m("20260909000057_pgcrypto_search_path.sql")).toContain("search_path = public, extensions");
  });
  it("058 no longer uses MAX(uuid) or the missing property_units table", () => {
    const s = m("20260909000058_fix_broken_manager_rpcs.sql");
    expect(s).not.toMatch(/MAX\(pa\.(property|unit)_id\)/);
    expect(s).not.toMatch(/JOIN property_units/);
    expect(s).toContain("SELECT c.created_at,c.id");
  });
});

describe("migration 059", () => {
  it("uses columns that exist", () => {
    const s = read("supabase/migrations/20260909000059_fix_unused_broken_rpcs.sql");
    expect(s).toContain("not_after");
    const code = s.split("\n").filter((l) => !l.startsWith("--") && !l.includes("RETURNS TABLE")).join("\n");
    expect(code).not.toMatch(/expires_at|pr\.occupied_units|a\.description/);
  });
});

describe("migrations 060-061 (unguarded definer functions)", () => {
  it("060 revokes the three _core helpers from authenticated", () => {
    const s = read("supabase/migrations/20260909000060_revoke_internal_core_functions.sql");
    for (const f of ["_approvals_core", "_arrears_ageing_core", "_client_money_core"]) {
      expect(s).toMatch(new RegExp(`REVOKE EXECUTE ON FUNCTION public\\.${f}\\([^)]*\\) FROM PUBLIC, anon, authenticated`));
    }
  });
  it("061 guards refresh_property_occupancy_atomic and agency_id_for_user", () => {
    const s = read("supabase/migrations/20260909000061_restrict_occupancy_refresh_and_agency_lookup.sql");
    expect(s).toContain("can_access_property(p_property_id, auth.uid())");
    expect(s).toContain("p_user_id IS NOT DISTINCT FROM auth.uid()");
  });
});

describe("migrations 062-067 (admin registration and role management)", () => {
  const m = (n: string) => read(`supabase/migrations/${n}`);
  it("062 gates writes of unapproved managers on core tables, not on onboarding/billing tables", () => {
    const s = m("20260909000062_block_unapproved_operator_writes.sql");
    expect(s).toContain("actor_is_unapproved_operator");
    expect(s).toContain("BEFORE INSERT OR UPDATE OR DELETE");
    for (const t of ["'properties'", "'tenants'", "'invoices'", "'broadcast_campaigns'", "'payment_collection_accounts'"]) expect(s).toContain(t);
    expect(s).not.toMatch(/'manager_profiles'|'user_roles'|'profiles'/);
    expect(s).toContain("COALESCE(ur.approval_status,'approved')");
  });
  it("063/064 restrict sub-manager and team-member targets", () => {
    for (const f of ["20260909000063_harden_provision_submanager.sql", "20260909000064_harden_landlord_team_member.sql"]) {
      const s = m(f);
      expect(s).toContain("already belongs to another");
      expect(s).toContain("already has another role");
      expect(s).toContain("'tenant','landlord','payer'");
    }
    expect(m("20260909000063_harden_provision_submanager.sql")).toContain("WHERE submanager_permissions.manager_id=EXCLUDED.manager_id");
  });
  it("065 and 066 use NULL-safe guards", () => {
    expect(m("20260909000065_fix_remove_platform_admin_null_guard.sql")).toContain("v_actor IS DISTINCT FROM 'owner'");
    expect(m("20260909000066_loan_transition_null_guard.sql")).toContain("v_manager IS DISTINCT FROM auth.uid()");
  });
  it("067 refuses a missing or mismatched invitation email", () => {
    expect(m("20260909000067_landlord_invitation_requires_email_match.sql")).toContain("v_email IS NULL OR lower(v_email) <> lower(v_inv.email)");
  });
});

describe("migrations 068-069 and gate exemption", () => {
  const m = (n: string) => read(`supabase/migrations/${n}`);
  it("068 resolves the payout role deterministically and limits platform staff", () => {
    const s = m("20260909000068_payout_role_resolution.sql");
    expect(s).not.toMatch(/FROM public\.user_roles WHERE user_id\s*=\s*v_uid LIMIT 1/);
    expect(s).toContain("ORDER BY CASE ur.role::text WHEN 'webhost' THEN 1");
    expect(s).toContain("Platform billing permission required");
    expect(s).toContain("platform-managed properties");
  });
  it("062 does not block landlords, payers or tenants that carry a placeholder pending manager role", () => {
    expect(m("20260909000062_block_unapproved_operator_writes.sql")).toContain("IN ('landlord','payer','tenant')");
  });
  it("069 removes the placeholder pending manager role on landlord acceptance", () => {
    expect(m("20260909000069_landlord_acceptance_drops_placeholder_manager_role.sql")).toContain("approval_status = 'pending'");
  });
});

describe("migration 070 (role resolution NULL safety)", () => {
  it("refuses a missing role and picks roles deterministically", () => {
    const s = read("supabase/migrations/20260909000070_role_resolution_null_safe_guards.sql").split("\n").filter((l) => !l.startsWith("--")).join("\n");
    expect(s).not.toMatch(/SELECT\s+role\s+INTO\s+v_role/i);
    expect((s.match(/IF v_role IS NULL THEN RAISE EXCEPTION 'Authorization required'/g) ?? []).length).toBe(5);
    expect((s.match(/ORDER BY CASE ur\.role::text WHEN 'webhost' THEN 1/g) ?? []).length).toBe(5);
    for (const f of ["create_fraud_flag_atomic", "create_dispute_atomic", "resolve_dispute_atomic", "transition_notification_failure_atomic", "claim_notification_failure_retry_atomic"]) expect(s).toContain(f);
  });
});

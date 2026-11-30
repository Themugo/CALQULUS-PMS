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

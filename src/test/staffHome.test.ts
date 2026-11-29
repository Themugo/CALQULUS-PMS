import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { staffHomeFor } from "@/features/dashboard/lib/staffHome";
import type { SubmanagerPermissions } from "@/features/auth/AuthContext";

const none: SubmanagerPermissions = {
  can_view_properties: false, can_view_tenants: false, can_view_leases: false, can_view_invoices: false,
  can_view_maintenance: false, can_view_contracts: false, can_view_activity_logs: false,
  restrict_to_assigned_properties: false, can_record_payments: false, can_edit_tenants: false,
  can_manage_maintenance: false, can_create_invoices: false, can_approve_moveouts: false,
  can_send_notices: false, can_upload_documents: false, assigned_property_ids: [], manager_id: null,
};
const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");

describe("staff role homes", () => {
  it("narrow profiles land on the matching home", () => {
    expect(staffHomeFor({ ...none, can_view_invoices: true, can_record_payments: true })).toBe("accountant");
    expect(staffHomeFor({ ...none, can_view_leases: true, can_edit_tenants: true })).toBe("leasing");
    expect(staffHomeFor({ ...none, can_view_maintenance: true, can_manage_maintenance: true })).toBe("maintenance");
    expect(staffHomeFor({ ...none, can_view_tenants: true, can_send_notices: true })).toBe("support");
  });
  it("broad or missing profiles keep the full dashboard", () => {
    expect(staffHomeFor({ ...none, can_view_invoices: true, can_view_leases: true })).toBe("full");
    expect(staffHomeFor(null)).toBe("full");
    expect(staffHomeFor(none)).toBe("full");
  });
  it("role homes are routed, and governance panels are collapsed", () => {
    const r = read("src/app/routes.ts");
    expect(r).toContain('path: "/", element: SubmanagerHome');
    expect(r).toContain('path: "/dashboard/accountant", element: AccountantDashboard');
    expect(r).not.toContain('path: "/dashboard/accountant", redirect');
    const d = read("src/features/dashboard/pages/Dashboard.tsx");
    expect(d).toContain('title="Finance and governance"');
    expect(read("src/features/statements/pages/Statements.tsx")).toContain("AgencyLandlordStatementPack manager");
  });
});

describe('Phase 2: dashboard deposit refund scoping', () => {
  it('never filters deposit_refunds by a non-existent manager_id column', () => {
    const src = fs.readFileSync('src/features/dashboard/lib/dashboardStats.ts', 'utf8');
    expect(src).not.toMatch(/from\('deposit_refunds'\)[^;]*\.eq\('manager_id'/s);
    expect(src).toContain("tenants!inner(manager_id)");
  });
});

describe('Phase 2: collected rent uses cash received', () => {
  it('overrides invoice-based collectedRent with completed payment_transactions', () => {
    const src = fs.readFileSync('src/features/dashboard/lib/dashboardStats.ts', 'utf8');
    expect(src).toContain('fetchCashCollectedThisMonth');
    expect(src).toMatch(/from\('payment_transactions'\)[\s\S]*\.eq\('status', 'completed'\)/);
    expect(src).toContain('if (cash === null) return withGap;');
  });
});

describe('Migration 040: finance scope alignment', () => {
  it('requires assignment to every manager property before a sub-manager gets portfolio money', () => {
    const sql = fs.readFileSync('supabase/migrations/20260909000040_finance_scope_alignment.sql', 'utf8');
    expect(sql).toContain('submanager_property_assignments');
    expect(sql).toContain('NOT EXISTS');
    expect(sql).toContain('restrict_to_assigned_properties');
  });
});

describe('Migration 041: sub-manager scope checks and dashboard RPC', () => {
  const sql = fs.readFileSync('supabase/migrations/20260909000041_submanager_scope_checks_dashboard_rpc_fix.sql', 'utf8');
  it('checks the assignments table, not the permissions array', () => {
    expect(sql).toContain('submanager_property_assignments');
    expect(sql).not.toContain('assigned_property_ids');
  });
  it('no longer reads deposit_refunds.manager_id', () => {
    expect(sql).not.toMatch(/FROM deposit_refunds\s+WHERE manager_id = p_manager_id/);
    expect(sql).toContain('dr.tenant_id IN');
  });
});
